# dam 0.13.0 makes thumbnails and previews of PDFs. Queues a job that makes them for the PDFs
# already in the library; the worker does that after the upgrade, one at a time and after all
# other work.
class MakePdfPreviews < ActiveRecord::Migration[8.1]
  def up
    Dam::PdfPreviewJob.perform_later
  end

  def down
    # Nothing to undo: previews can stay.
  end
end
