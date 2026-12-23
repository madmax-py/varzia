require "test_helper"

class LaughsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:fulano)
    @headers = auth_headers_for(@user)
    @meme = users(:ciclano).memes.create!(caption: "kkk")
  end

  test "requires a token" do
    post meme_laugh_url(@meme)

    assert_response :unauthorized
  end

  test "laughs once, even when repeated" do
    2.times do
      post meme_laugh_url(@meme), headers: @headers
      assert_response :success
      assert_equal({ "laughed" => true, "laugh_count" => 1 }, response.parsed_body)
    end

    assert_equal 1, @meme.laughs.count
  end

  test "takes the laugh back, even when repeated" do
    @meme.laughs.create!(user: @user)
    @meme.laughs.create!(user: users(:ciclano))

    2.times do
      delete meme_laugh_url(@meme), headers: @headers
      assert_response :success
      assert_equal({ "laughed" => false, "laugh_count" => 1 }, response.parsed_body)
    end
  end

  test "can't laugh at a meme the user can't see" do
    Block.create!(blocker: users(:ciclano), blocked: @user)

    post meme_laugh_url(@meme), headers: @headers

    assert_response :not_found
    assert_equal 0, @meme.reload.laugh_count
  end
end
