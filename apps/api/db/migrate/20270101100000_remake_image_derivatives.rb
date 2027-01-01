# dam 0.12.3: thumbnails and previews declared the original's resolution (0.024 dpi for one photo,
# which ran the Mac app out of memory) and carried its metadata, GPS position included. Queues a
# job that remakes them for every existing image; the worker does the work after the upgrade.
class RemakeImageDerivatives < ActiveRecord::Migration[8.1]
  def up
    Dam::RemakeImageDerivativesJob.perform_later
  end

  def down
    # Nothing to undo: derivatives are remade from the originals.
  end
end
