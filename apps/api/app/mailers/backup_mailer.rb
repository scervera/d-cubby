class BackupMailer < ApplicationMailer
  # To the owner and admins, when a backup fails.
  def failed(run)
    @run = run
    @org_name = Organization.current&.name || "D-cubby"
    @url = "#{ENV.fetch('APP_URL', 'http://localhost:4080').chomp('/')}/settings/backups"
    @last_success = BackupRun.succeeded.recent.first
    recipients = User.active.where(role: %w[owner admin]).pluck(:email)
    return if recipients.empty?

    mail(to: recipients, subject: "D-cubby backup failed (#{@org_name})")
  end
end
