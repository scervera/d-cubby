# A stable identifier for this D-cubby library, for clients (the Mac app names its Finder
# folder after it). It doesn't change with the server's address, and it travels with the
# database through backups and restores. Existing rows get one from the default
# (gen_random_uuid is built into PostgreSQL 13 and later).
class AddServerIdToOrganizations < ActiveRecord::Migration[8.1]
  def change
    add_column :organizations, :server_id, :uuid, default: -> { "gen_random_uuid()" }, null: false
  end
end
