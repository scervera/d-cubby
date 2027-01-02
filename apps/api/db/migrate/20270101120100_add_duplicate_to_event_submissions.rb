# An approved submission whose file the library already had: asset_id is an asset that somebody
# else added, so its guest isn't shown as the one who sent it.
class AddDuplicateToEventSubmissions < ActiveRecord::Migration[8.1]
  def change
    add_column :event_submissions, :duplicate, :boolean, default: false, null: false
  end
end
