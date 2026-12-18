# Events: people without an account send photos and videos, after confirming a mobile number
# or email address with a code. Submissions stay out of the DAM until someone approves them.
class CreateEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :events do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :name, null: false
      t.text :description
      # Part of the invitation link: /e/<token>.
      t.string :token, null: false, index: { unique: true }
      t.datetime :closes_at, null: false
      t.datetime :published_at
      t.datetime :closed_at
      t.integer :max_file_size_mb, null: false, default: 2048
      t.integer :max_files_per_guest, null: false, default: 100
      t.timestamps
    end

    create_table :event_terms do |t|
      t.references :event, null: false, foreign_key: { on_delete: :cascade }
      t.integer :version, null: false
      t.text :body, null: false
      t.datetime :created_at, null: false
      t.index %i[event_id version], unique: true
    end

    # The submitter record, one per confirmed contact and event.
    create_table :event_guests do |t|
      t.references :event, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :email
      t.string :mobile
      t.string :confirmed_channel, null: false
      # The confirmed email address or mobile number.
      t.string :confirmed_contact, null: false
      t.datetime :removed_at
      t.timestamps
      t.index %i[event_id confirmed_channel confirmed_contact], unique: true, name: "index_event_guests_on_confirmed_contact"
    end

    # One device signing up: what was entered and agreed to, the code, then the device's token.
    create_table :event_signups do |t|
      t.references :event, null: false, foreign_key: { on_delete: :cascade }
      t.references :guest, foreign_key: { to_table: :event_guests, on_delete: :cascade }
      t.references :terms, null: false, foreign_key: { to_table: :event_terms }
      t.string :uid, null: false, index: { unique: true }
      t.string :name, null: false
      t.string :email
      t.string :mobile
      t.string :channel, null: false
      t.datetime :terms_accepted_at, null: false
      t.datetime :texts_accepted_at
      t.string :code_digest
      t.datetime :code_expires_at
      t.integer :code_attempts, null: false, default: 0
      t.datetime :confirmed_at
      t.string :token_digest, index: { unique: true }
      t.timestamps
    end

    # Codes sent lately, for the limits in Events::CodeLimits. No plain contacts.
    create_table :event_code_sends do |t|
      t.references :event, null: false, foreign_key: { on_delete: :cascade }
      t.string :contact_digest, null: false
      t.string :ip
      t.datetime :created_at, null: false, index: true
      t.index %i[contact_digest created_at]
    end

    create_table :event_submissions do |t|
      t.references :event, null: false, foreign_key: { on_delete: :cascade }
      t.references :guest, null: false, foreign_key: { to_table: :event_guests, on_delete: :cascade }
      t.references :asset, foreign_key: { to_table: :dam_assets, on_delete: :nullify }
      t.references :reviewed_by, foreign_key: { to_table: :users, on_delete: :nullify }
      # Chosen by the device, so asking again for the same file resumes it.
      t.string :client_id, null: false
      t.string :filename, null: false
      t.bigint :byte_size, null: false
      t.string :content_type
      t.string :status, null: false, default: "uploading"
      t.string :error
      t.datetime :reviewed_at
      t.datetime :purge_after
      t.timestamps
      t.index %i[guest_id client_id], unique: true
      t.index %i[event_id status]
    end
  end
end
