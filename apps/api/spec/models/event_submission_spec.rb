require "rails_helper"

RSpec.describe EventSubmission do
  it "takes photos and videos from guests, but not design files" do
    expect(described_class.accepted_types).to include("image/jpeg", "image/heic", "video/quicktime")
    expect(described_class.accepted_types).not_to include("image/vnd.adobe.photoshop", "image/x-pixelmator", "application/pdf")
  end
end
