# One row per backup attempt (scheduled, from Settings → Backups, or from dcubby backup).
# Its rows are left out of backups (Backups::Database), so a restore starts with no history.
class CreateBackupRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :backup_runs do |t|
      t.string :status, null: false, default: "running"   # running | succeeded | failed
      t.string :trigger, null: false                      # scheduled | manual | cli
      t.references :requested_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :started_at, null: false
      t.datetime :finished_at
      t.string :snapshot_id
      t.integer :assets_count
      t.integer :files_count
      t.integer :files_copied
      t.bigint :bytes_copied
      t.bigint :total_bytes
      t.integer :missing_count, null: false, default: 0
      t.integer :mismatched_count, null: false, default: 0
      t.integer :pruned_count, null: false, default: 0
      t.text :error
      t.timestamps
    end
    add_index :backup_runs, :started_at
  end
end
