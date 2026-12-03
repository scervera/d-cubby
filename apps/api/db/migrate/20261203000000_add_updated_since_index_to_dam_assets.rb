# dam 0.4.0: GET /assets?updated_since= filters and orders by these columns.
class AddUpdatedSinceIndexToDamAssets < ActiveRecord::Migration[8.1]
  def change
    add_index :dam_assets, [ :tenant_id, :updated_at, :id ]
  end
end
