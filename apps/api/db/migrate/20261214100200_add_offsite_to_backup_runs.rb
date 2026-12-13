# The off-site copy of each backup (Backups::Offsite::Push). offsite_status is nil when
# there's no off-site copy set up.
class AddOffsiteToBackupRuns < ActiveRecord::Migration[8.1]
  def change
    change_table :backup_runs, bulk: true do |t|
      t.string :offsite_status            # nil | succeeded | failed
      t.text :offsite_error
      t.integer :offsite_files_copied
      t.bigint :offsite_bytes_copied
      t.datetime :offsite_finished_at
    end
  end
end
