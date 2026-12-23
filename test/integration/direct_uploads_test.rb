require "test_helper"

class DirectUploadsTest < ActionDispatch::IntegrationTest
  test "the built-in direct upload endpoint is closed" do
    blob = { filename: "a.png", byte_size: 1, checksum: "x", content_type: "image/png" }

    assert_no_difference "ActiveStorage::Blob.count" do
      post rails_direct_uploads_url, params: { blob: }, as: :json
    end

    assert_response :not_found
  end
end
