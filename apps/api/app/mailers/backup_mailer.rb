class BackupMailer < ApplicationMailer
  # To the owner and admins, when a backup fails.
  def failed(run)
    prepare(run)
    @last_success = BackupRun.succeeded.recent.first
    send_to_admins("D-cubby backup failed (#{@org_name})")
  end

  # To the owner and admins, when a backup was made but couldn't be copied off-site.
  def offsite_failed(run)
    prepare(run)
    @location = Backups::Offsite.location
    @last_offsite = BackupRun.where(offsite_status: "succeeded").recent.first
    send_to_admins("D-cubby backup wasn't copied off-site (#{@org_name})")
  end

  private

  def prepare(run)
    @run = run
    @org_name = Organization.current&.name || "D-cubby"
    @url = "#{ENV.fetch('APP_URL', 'http://localhost:4080').chomp('/')}/settings/backups"
  end

  def send_to_admins(subject)
    recipients = User.active.where(role: %w[owner admin]).pluck(:email)
    return if recipients.empty?

    mail(to: recipients, subject: subject)
  end
end
