# dam 0.6.0: tag names are unique per tenant regardless of case. Merges tags that differ only
# by case ("Beach" and "beach") into one, then enforces it with an index.
class MakeDamTagNamesCaseInsensitive < ActiveRecord::Migration[8.1]
  def up
    Dam::Tag.reset_column_information
    Dam::Tag.merge_case_duplicates!
    remove_index :dam_tags, name: "index_dam_tags_on_tenant_id_and_name", if_exists: true
    add_index :dam_tags, "tenant_id, LOWER(name)", unique: true, name: "index_dam_tags_on_tenant_id_and_lower_name"
  end

  def down
    remove_index :dam_tags, name: "index_dam_tags_on_tenant_id_and_lower_name"
    add_index :dam_tags, [ :tenant_id, :name ], unique: true, name: "index_dam_tags_on_tenant_id_and_name"
  end
end
