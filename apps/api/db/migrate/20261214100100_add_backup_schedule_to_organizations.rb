# When backups run on their own, and how many are kept.
class AddBackupScheduleToOrganizations < ActiveRecord::Migration[8.1]
  def change
    change_table :organizations, bulk: true do |t|
      t.integer :backup_hour            # 0-23, UTC; nil = no scheduled backups
      t.integer :backup_keep, default: 14, null: false
    end
  end
end
