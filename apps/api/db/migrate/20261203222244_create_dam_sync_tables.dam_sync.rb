# This migration comes from dam_sync (originally 20261203000000)
class CreateDamSyncTables < ActiveRecord::Migration[8.0]
  def change
    create_table :dam_sync_devices do |t|
      t.references :user, null: false, foreign_key: { to_table: Dam.user_class.table_name, on_delete: :cascade }
      t.string :name, null: false
      t.string :token_digest, null: false, index: { unique: true }
      t.datetime :last_seen_at, null: false
      t.datetime :revoked_at
      t.timestamps
    end

    create_table :dam_sync_pins do |t|
      t.references :device, null: false, index: false, foreign_key: { to_table: :dam_sync_devices, on_delete: :cascade }
      t.references :asset, null: false, foreign_key: { to_table: :dam_assets, on_delete: :cascade }
      t.datetime :created_at, null: false
      t.index [ :device_id, :asset_id ], unique: true
    end

    # No foreign key to the item: the row outlives it, as its tombstone.
    create_table :dam_sync_changes, primary_key: [ :item_type, :item_id ] do |t|
      t.string :item_type, null: false
      t.bigint :item_id, null: false
      t.references :tenant, null: false, index: false,
                            foreign_key: { to_table: Dam.tenant_class.table_name, on_delete: :cascade }
      t.bigserial :position, null: false
      t.datetime :changed_at, null: false
      t.index [ :tenant_id, :position ], unique: true
    end
  end
end
