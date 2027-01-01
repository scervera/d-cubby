require "rails_helper"

# How Dam::PdfPreviewJob behaves in D-cubby's queue (config/queue.yml: one pool of 3 threads).
RSpec.describe Dam::PdfPreviewJob do
  around do |example|
    adapter = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = :solid_queue
    example.run
  ensure
    ActiveJob::Base.queue_adapter = adapter
  end

  def claim(count) = SolidQueue::ReadyExecution.claim("*", count, nil).map(&:job)
  def finish(job) = SolidQueue::ClaimedExecution.find_by!(job_id: job.id).perform

  it "runs one PDF at a time, after other work, and new uploads before the backlog" do
    backlog = [ -1, -2 ].map { |id| described_class.perform_later(id) }
    upload = described_class.set(priority: described_class::NEW_UPLOAD_PRIORITY).perform_later(-3)
    other = Dam::ThumbnailGenerationJob.perform_later(-4)

    # Three free threads: the other job goes first, and only one PDF joins it.
    expect(claim(1).map(&:active_job_id)).to eq([ other.job_id ])
    pdf = claim(1).sole
    expect(pdf.active_job_id).to eq(backlog.first.job_id)
    expect(claim(1)).to be_empty

    finish(pdf)
    following = claim(3)
    expect(following.map(&:active_job_id)).to eq([ upload.job_id ])

    finish(following.first)
    expect(claim(3).map(&:active_job_id)).to eq([ backlog.last.job_id ])
  end

  it "keeps its turn while it waits behind a busy queue" do
    2.times { |n| described_class.perform_later(-1 - n) }

    travel 3.hours do
      SolidQueue::Semaphore.expired.delete_all
      SolidQueue::BlockedExecution.unblock(10)
      expect(claim(3).size).to eq(1)
    end
  end

  it "goes on with the next PDF when the worker dies while drawing one" do
    first, second = [ -1, -2 ].map { |id| described_class.perform_later(id) }
    worker = SolidQueue::Process.register(kind: "Worker", pid: 1, hostname: "test", name: "worker-test")
    dying = SolidQueue::ReadyExecution.claim("*", 3, worker.id).map(&:job)
    expect(dying.map(&:active_job_id)).to eq([ first.job_id ])

    worker.prune
    expect(claim(3).map(&:active_job_id)).to eq([ second.job_id ])
  end
end
