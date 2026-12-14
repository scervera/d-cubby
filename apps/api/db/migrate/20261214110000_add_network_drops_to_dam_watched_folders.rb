# dam 0.9.0: network drops into watched folders (see the gem's CHANGELOG).
class AddNetworkDropsToDamWatchedFolders < ActiveRecord::Migration[8.1]
  def up
    change_table :dam_watched_folders, bulk: true do |t|
      t.boolean :network_drops, default: false, null: false
      t.string :drop_access, default: "writers", null: false
      t.json :drop_group_ids, default: [], null: false
      t.string :dav_slug
    end
    add_index :dam_watched_folders, %i[tenant_id dav_slug], unique: true
    Dam::WatchedFolder.reset_column_information
    Dam::WatchedFolder.assign_missing_dav_slugs!
  end

  def down
    remove_index :dam_watched_folders, %i[tenant_id dav_slug]
    change_table :dam_watched_folders, bulk: true do |t|
      t.remove :network_drops, :drop_access, :drop_group_ids, :dav_slug
    end
  end
end
