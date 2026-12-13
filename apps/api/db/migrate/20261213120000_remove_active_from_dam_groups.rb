# dam 0.7.0: groups no longer have an active flag, and their names are unique per organization
# regardless of case. Groups that were off are listed again once the column is gone, so they
# can be deleted; clashing names become "Design (2)", "Design (3)", ...
class RemoveActiveFromDamGroups < ActiveRecord::Migration[8.1]
  def up
    remove_column :dam_groups, :active
    Dam::Group.reset_column_information
    Dam::Group.rename_duplicate_names!
    add_index :dam_groups, "tenant_id, LOWER(name)", unique: true, name: "index_dam_groups_on_tenant_id_and_lower_name"
  end

  def down
    remove_index :dam_groups, name: "index_dam_groups_on_tenant_id_and_lower_name"
    add_column :dam_groups, :active, :boolean, default: true
    add_index :dam_groups, [ :owner_id, :active ]
  end
end
