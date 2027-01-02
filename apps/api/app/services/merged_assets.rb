# When the library's duplicates are merged (Settings → Duplicates), the dam gem moves its own
# records to the asset that is kept and announces each copy with "asset_merging.dam"; this moves
# D-cubby's. It runs inside the merge's transaction: an error here leaves the copy as it was.
module MergedAssets
  module_function

  def move(copy, kept)
    # As when a guest sends a file the library already has: the asset isn't the guest's own.
    EventSubmission.where(asset_id: copy.id).update_all(asset_id: kept.id, duplicate: true, updated_at: Time.current)
    keep_downloaded(copy, kept) if defined?(DamSync::Pin)
  end

  # Devices that keep the copy downloaded keep the other asset instead. The copy's own pins go
  # when it is removed for good, so one that is restored is still kept.
  def keep_downloaded(copy, kept)
    device_ids = DamSync::Pin.where(asset_id: copy.id).pluck(:device_id)
    DamSync::Pin.insert_all(device_ids.map { |id| { device_id: id, asset_id: kept.id } }, unique_by: %i[device_id asset_id]) if device_ids.any?
  end
  private_class_method :keep_downloaded
end
