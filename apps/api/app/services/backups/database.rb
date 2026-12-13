require "open3"

module Backups
  # pg_dump and pg_restore for the app's database, with the connection settings Rails uses.
  # Solid Queue and Solid Cache keep their tables in a backup but not their rows: queued jobs
  # and cached values mean nothing on a restored server. Nor does the backup history, which
  # describes the backups of the server that made it.
  #
  # PG_BIN_DIR picks the PostgreSQL client tools (a development machine may have an older
  # pg_dump on its PATH, which refuses a newer server).
  class Database
    EXCLUDED_DATA = %w[solid_queue_* solid_cache_* backup_runs].freeze

    def initialize(config = ActiveRecord::Base.connection_db_config.configuration_hash)
      @config = config
    end

    def name = @config[:database]

    def dump(path)
      run("pg_dump", "--format=custom", "--no-owner", "--no-privileges",
          *EXCLUDED_DATA.map { |pattern| "--exclude-table-data=#{pattern}" },
          "--file=#{path}", name)
    end

    # Replaces the database with the dump: drops it, creates it empty, restores into it.
    # Nothing may be connected to it (the restore stops the api and worker first).
    def restore(path, database: name)
      run("dropdb", "--force", "--if-exists", database)
      run("createdb", database)
      run("pg_restore", "--no-owner", "--no-privileges", "--exit-on-error", "--dbname=#{database}", path)
    end

    def client_version
      run("pg_dump", "--version")[/\d+(\.\d+)?/]
    end

    private

    def run(tool, *args)
      output, status = Open3.capture2e(pg_env, executable(tool), *args)
      raise Error, "#{tool} failed: #{output.strip.lines.last(5).join.strip}" unless status.success?

      output
    rescue Errno::ENOENT
      raise Error, "#{tool} isn't installed"
    end

    def executable(tool)
      dir = ENV["PG_BIN_DIR"].presence
      dir ? File.join(dir, tool) : tool
    end

    def pg_env
      { "PGHOST" => @config[:host], "PGPORT" => @config[:port]&.to_s, "PGUSER" => @config[:username],
        "PGPASSWORD" => @config[:password], "PGDATABASE" => nil }.transform_values { |v| v.presence }
    end
  end
end
