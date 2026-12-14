# Passwords for apps that can only send an email and password (Finder, Windows Explorer,
# Cyberduck over WebDAV). Only a digest of each is stored.
class CreateAppPasswords < ActiveRecord::Migration[8.1]
  def change
    create_table :app_passwords do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :token_digest, null: false, index: { unique: true }
      t.datetime :last_used_at
      t.datetime :revoked_at
      t.timestamps
    end
  end
end
