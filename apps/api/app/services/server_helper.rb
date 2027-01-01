require "base64"
require "securerandom"

# The server helper (Licensed Edition): a small process on the server's own computer
# (`dcubby helper run`, kept running by a LaunchAgent on a Mac or a systemd unit on Linux)
# that runs a fixed list of dcubby commands for the server's owner. The Mac app uses it to
# set up backups, restore and move storage from another Mac, through this API.
#
# The two talk through files in a folder on that computer (`<install>/helper`), mounted in
# the api container at SERVER_HELPER_PATH. Nothing listens on the network, and a job's
# state survives a restore, which replaces the database and restarts this app.
#
#   requests/<id>.req   a job asked for, written here: KEY=base64(value) lines. The helper
#                       takes it within a second, and deletes it (secrets included).
#   jobs/<id>/output    what a command that prints JSON printed (stdout; its log is stderr)
#   jobs/<id>/status    written by the helper: KEY=value lines (STATE running|done, COMMAND,
#                       EXIT, STARTED_AT, FINISHED_AT)
#   jobs/<id>/log       what the command printed (dcubby never prints a secret)
#   heartbeat           written by the helper every few seconds (VERSION, AT)
#
# The helper checks every request again against its own list (dcubby, helper_command):
# this list is the first check, not the only one.
module ServerHelper
  class Error < StandardError; end

  ID_PATTERN = /\A[0-9a-f]{24}\z/
  BACKUP_ID = /\A(\d{8}-\d{6}|latest)\z/
  # Seconds without a heartbeat before the helper counts as stopped.
  HEARTBEAT_TIMEOUT = 20
  LOG_CHUNK = 256 * 1024
  OUTPUT_LIMIT = 4 * 1024 * 1024

  # Each command: the params and secrets it takes, and whether the owner confirms it with
  # their password (anything that changes the server).
  COMMANDS = {
    "status" => {},
    "check" => {},
    "backup" => {},
    "backup_list" => { params: %w[from offsite] },
    "backup_show" => { params: %w[backup_id from offsite], secrets: %w[restore_passphrase] },
    "backup_setup" => { params: %w[folder], secrets: %w[backup_passphrase], confirm: true },
    "offsite_setup" => { params: %w[endpoint region bucket prefix access_key_id], secrets: %w[secret_access_key], confirm: true },
    "offsite_off" => { confirm: true },
    "storage_set" => { params: %w[provider folder endpoint region bucket access_key_id public_endpoint],
                       secrets: %w[secret_access_key], confirm: true },
    "restore" => { params: %w[backup_id from offsite with_settings migrate_storage], secrets: %w[restore_passphrase],
                   confirm: true },
    "restart" => { confirm: true }
  }.freeze

  BOOLEANS = %w[offsite with_settings migrate_storage].freeze
  PATHS = %w[from folder].freeze
  URLS = %w[endpoint public_endpoint].freeze

  module_function

  def path = ENV["SERVER_HELPER_PATH"].presence

  # Set up on this server (dcubby helper on mounts the folder) and licensed.
  def enabled? = path.present? && File.directory?(path) && Dam.feature_flags[:desktop_sync] == true

  def confirm?(command) = COMMANDS.dig(command, :confirm) == true

  # The helper's last heartbeat: { version:, at: } or nil.
  def heartbeat
    values = read_values(File.join(path, "heartbeat"))
    return if values.empty?

    { version: values["VERSION"], at: Time.zone.parse(values["AT"].to_s) }
  rescue ArgumentError
    nil
  end

  def online?
    beat = heartbeat
    beat&.dig(:at).present? && beat[:at] > HEARTBEAT_TIMEOUT.seconds.ago
  end

  def overview
    beat = heartbeat
    { online: online?, version: beat&.dig(:version), last_seen_at: beat&.dig(:at)&.iso8601,
      jobs: recent_jobs.map { |id| job(id).except(:log, :next_offset) } }
  end

  # Checks the command and writes the request. Returns the job id. Raises Error with a
  # message for people when the command or a value isn't allowed.
  def request(command, params: {}, secrets: {}, user:)
    spec = COMMANDS[command] or raise Error, "Unknown command: #{command}"
    params = check_params(command, spec, params.to_h.stringify_keys)
    secrets = check_secrets(spec, secrets.to_h.stringify_keys)

    id = SecureRandom.hex(12)
    lines = { "COMMAND" => command, "BY" => user.email }
    params.each { |key, value| lines["P_#{key.upcase}"] = value.to_s }
    secrets.each { |key, value| lines["S_#{key.upcase}"] = value }
    write_request(id, lines)
    id
  end

  # A job's state and its log from offset: queued (not taken yet), running, done (with its
  # exit status) or nil when there's no such job.
  def job(id, offset: 0)
    return unless ID_PATTERN.match?(id.to_s)

    dir = File.join(path, "jobs", id)
    unless File.directory?(dir)
      return File.file?(request_file(id)) ? { id: id, state: "queued", log: "", next_offset: 0 } : nil
    end

    status = read_values(File.join(dir, "status"))
    log, next_offset = read_log(File.join(dir, "log"), offset.to_i)
    state = status["STATE"].presence || "running"
    { id: id, command: status["COMMAND"], state: state,
      exit_code: status["EXIT"].presence&.to_i, started_at: status["STARTED_AT"].presence,
      finished_at: status["FINISHED_AT"].presence, log: log, next_offset: next_offset,
      output: (read_output(File.join(dir, "output")) if state == "done") }
  end

  # The 10 newest jobs, waiting ones first.
  def recent_jobs
    queued = Dir.glob(File.join(path, "requests", "*.req")).map { |f| File.basename(f, ".req") }
    done = Dir.glob(File.join(path, "jobs", "*")).select { |d| File.directory?(d) }
              .sort_by { |d| -File.mtime(d).to_f }.map { |d| File.basename(d) }
    (queued + done).grep(ID_PATTERN).uniq.first(10)
  end

  def check_params(command, spec, params)
    unknown = params.keys - Array(spec[:params])
    raise Error, "#{command} doesn't take #{unknown.join(', ')}" if unknown.any?

    params.each_with_object({}) do |(key, value), checked|
      next if value.nil?

      checked[key] = if BOOLEANS.include?(key) then boolean(key, value)
      elsif PATHS.include?(key) then folder(key, value)
      elsif URLS.include?(key) then url(key, value)
      elsif key == "backup_id" then backup_id(value)
      elsif key == "provider" then provider(value)
      else plain(key, value)
      end
    end.tap { |checked| check_required(command, checked) }
  end

  def check_required(command, params)
    case command
    when "backup_setup" then raise Error, "Choose a folder for the backups." if params["folder"].blank?
    when "offsite_setup" then raise Error, "The off-site copy needs a bucket." if params["bucket"].blank?
    when "storage_set"
      raise Error, "Choose this server's disk (local) or a bucket (s3)." if params["provider"].blank?
      raise Error, "A bucket is needed." if params["provider"] == "s3" && params["bucket"].blank?
    end
    raise Error, "Restore from another folder or off-site, not both." if params["from"].present? && params["offsite"] == "true"
  end

  def check_secrets(spec, secrets)
    unknown = secrets.keys - Array(spec[:secrets])
    raise Error, "Not taken here: #{unknown.join(', ')}" if unknown.any?

    secrets.compact.each do |key, value|
      raise Error, "#{key} can't contain line breaks." if value.to_s.match?(/[[:cntrl:]]/)
      raise Error, "#{key} is too long." if value.to_s.length > 1024
      next unless key == "backup_passphrase"
      raise Error, "Use at least 12 characters for the backup passphrase." if value.to_s.length < 12
      raise Error, "The backup passphrase can't contain a single quote (')." if value.to_s.include?("'")
    end
  end

  def boolean(key, value)
    return value.to_s if %w[true false].include?(value.to_s)

    raise Error, "#{key} must be true or false."
  end

  def folder(key, value)
    value = value.to_s
    return value if value.empty? && key == "folder"
    if !value.start_with?("/") || value.match?(/[[:cntrl:]]/) || value.split("/").include?("..") || value.length > 1024
      raise Error, "#{key} must be a full path on the server, starting with /."
    end

    value
  end

  def url(key, value)
    value = value.to_s
    return value if value.empty? || value.match?(%r{\Ahttps?://[^\s[:cntrl:]]+\z})

    raise Error, "#{key} must start with https:// (or http://)."
  end

  def backup_id(value)
    return value.to_s if BACKUP_ID.match?(value.to_s)

    raise Error, "That isn't a backup (see the list of backups)."
  end

  def provider(value)
    return value.to_s if %w[local s3].include?(value.to_s)

    raise Error, "Storage is local (this server's disk) or s3 (a bucket)."
  end

  def plain(key, value)
    value = value.to_s
    return value if value.match?(%r{\A[\w.\-/:]{0,255}\z})

    raise Error, "#{key} has characters that aren't allowed."
  end

  def request_file(id) = File.join(path, "requests", "#{id}.req")

  # Written under another name, then renamed: the helper never sees half a request.
  def write_request(id, lines)
    dir = File.join(path, "requests")
    FileUtils.mkdir_p(dir)
    temp = File.join(dir, ".#{id}.tmp")
    File.open(temp, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
      lines.each { |key, value| file.puts("#{key}=#{Base64.strict_encode64(value.to_s)}") }
    end
    File.rename(temp, request_file(id))
  end

  # KEY=value lines.
  def read_values(file)
    return {} unless File.file?(file)

    File.readlines(file, chomp: true).each_with_object({}) do |line, values|
      key, value = line.split("=", 2)
      values[key] = value.to_s if value && key.match?(/\A[A-Z_]+\z/)
    end
  end

  # What a command that prints JSON (status, backup_list, backup_show) printed: parsed, when
  # it is JSON.
  def read_output(file)
    return nil unless File.file?(file) && File.size(file) <= OUTPUT_LIMIT

    text = File.read(file).strip
    text.empty? ? nil : JSON.parse(text)
  rescue JSON::ParserError
    nil
  end

  def read_log(file, offset)
    return [ "", 0 ] unless File.file?(file)

    size = File.size(file)
    offset = offset.clamp(0, size)
    data = File.open(file, "rb") do |f|
      f.seek(offset)
      # At the end of the log, read gives nil (and nil.to_s is frozen): nothing new yet.
      f.read(LOG_CHUNK) || +""
    end
    data.force_encoding(Encoding::UTF_8)
    data = whole_characters(data) if data.bytesize == LOG_CHUNK
    [ data.scrub, offset + data.bytesize ]
  end

  # A full chunk without the end of a character it cuts in two (up to 3 bytes of UTF-8), so
  # that the next read starts with the whole character.
  def whole_characters(data)
    (1..3).each do |cut|
      break if data.valid_encoding?

      shorter = data.byteslice(0, data.bytesize - cut)
      return shorter if shorter.valid_encoding?
    end
    data
  end
end
