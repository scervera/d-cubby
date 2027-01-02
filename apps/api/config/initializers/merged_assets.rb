ActiveSupport::Notifications.subscribe("asset_merging.dam") do |event|
  MergedAssets.move(event.payload[:asset], event.payload[:into])
end
