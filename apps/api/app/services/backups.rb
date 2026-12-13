# Backups of the library (database and stored files) and the settings (.env, encrypted with
# the backup passphrase) to a folder on the server: a second disk, a USB drive or a NAS
# share. install.sh mounts the folder chosen as BACKUP_HOST_PATH at /backups and sets
# BACKUP_PATH; BACKUP_PASSPHRASE is in .env.
#
#   Backups::Create   makes a backup     (bin/rails d_cubby:backup:run, dcubby backup)
#   Backups::Restore  puts one back      (bin/rails d_cubby:backup:restore, dcubby restore)
#   Backups::Catalog  the folder layout and the backups in it (lib/backups, plain Ruby)
module Backups
  class Error < StandardError; end
  class NotConfigured < Error; end
  class AlreadyRunning < Error; end

  NOT_CONFIGURED = "Backups aren't set up. Run: dcubby backup setup".freeze

  module_function

  def path = ENV["BACKUP_PATH"].presence

  def passphrase = ENV["BACKUP_PASSPHRASE"].presence

  def configured? = path.present? && passphrase.present?
end
