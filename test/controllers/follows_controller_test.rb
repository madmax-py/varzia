require "test_helper"

class FollowsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @fulano = users(:fulano)
    @ciclano = users(:ciclano)
    @headers = auth_headers_for(@fulano)
  end

  test "requires a token" do
    post user_follow_url("ciclano")

    assert_response :unauthorized
  end

  test "follows once, even when repeated" do
    2.times do
      post user_follow_url("ciclano"), headers: @headers
      assert_response :success
      assert_equal({ "following" => true, "followers_count" => 1 }, response.parsed_body)
    end

    assert @fulano.following?(@ciclano)
    assert_not @ciclano.following?(@fulano)
  end

  test "unfollows, even when repeated" do
    Follow.create!(follower: @fulano, followed: @ciclano)

    2.times do
      delete user_follow_url("ciclano"), headers: @headers
      assert_response :success
      assert_equal({ "following" => false, "followers_count" => 0 }, response.parsed_body)
    end
  end

  test "can't follow yourself" do
    post user_follow_url("fulano"), headers: @headers

    assert_response :unprocessable_content
  end

  test "can't follow someone who blocked you" do
    Block.create!(blocker: @ciclano, blocked: @fulano)

    post user_follow_url("ciclano"), headers: @headers

    assert_response :not_found
    assert_equal 0, Follow.count
  end
end
