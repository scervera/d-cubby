# dam 0.7.0: thumbnails and previews of transparent images were JPEG, with transparent areas
# black. Queues a job that remakes them as WebP for every existing image whose original has an
# alpha channel; the worker does the work after the upgrade.
class RemakeTransparentImageDerivatives < ActiveRecord::Migration[8.1]
  def up
    Dam::TransparentDerivativesJob.perform_later
  end

  def down
    # Nothing to undo: derivatives are remade from the originals.
  end
end
