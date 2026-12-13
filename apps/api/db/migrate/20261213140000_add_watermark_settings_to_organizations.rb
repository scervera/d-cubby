# The organization's watermark: its logo stamped on image downloads that ask for it.
class AddWatermarkSettingsToOrganizations < ActiveRecord::Migration[8.1]
  def change
    change_table :organizations, bulk: true do |t|
      t.boolean :watermark_enabled, default: false, null: false
      t.integer :watermark_opacity, default: 50, null: false   # percent
      t.integer :watermark_scale, default: 20, null: false     # percent of the image width
      t.string :watermark_position, default: "bottom_right", null: false
    end
  end
end
