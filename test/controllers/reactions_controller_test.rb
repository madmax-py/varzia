require "test_helper"

class ReactionsControllerTest < ActionDispatch::IntegrationTest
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
      assert_equal({ "laughed" => true, "laugh_count" => 1, "skulled" => false }, response.parsed_body)
    end

    assert_equal 1, @meme.laughs.count
  end

  test "takes the laugh back, even when repeated" do
    @meme.laughs.create!(user: @user)
    @meme.laughs.create!(user: users(:ciclano))

    2.times do
      delete meme_laugh_url(@meme), headers: @headers
      assert_response :success
      assert_equal({ "laughed" => false, "laugh_count" => 1, "skulled" => false }, response.parsed_body)
    end
  end

  test "can't laugh at a meme the user can't see" do
    Block.create!(blocker: users(:ciclano), blocked: @user)

    post meme_laugh_url(@meme), headers: @headers

    assert_response :not_found
    assert_equal 0, @meme.reload.laugh_count
  end

  test "gives one skull, even when repeated, without telling the count" do
    2.times do
      post meme_skull_url(@meme), headers: @headers
      assert_response :success
      assert_equal({ "laughed" => false, "laugh_count" => 0, "skulled" => true }, response.parsed_body)
    end

    assert_equal 1, @meme.reload.skull_count
    assert_equal 0, Notification.count
  end

  test "one reaction takes the place of the other" do
    post meme_laugh_url(@meme), headers: @headers
    post meme_skull_url(@meme), headers: @headers
    assert_equal({ "laughed" => false, "laugh_count" => 0, "skulled" => true }, response.parsed_body)

    post meme_laugh_url(@meme), headers: @headers
    assert_equal({ "laughed" => true, "laugh_count" => 1, "skulled" => false }, response.parsed_body)
    assert_equal 0, @meme.reload.skull_count
  end

  test "takes the skull back, leaving a laugh alone" do
    @meme.skulls.create!(user: @user)
    2.times { delete meme_skull_url(@meme), headers: @headers }
    assert_response :success
    assert_equal 0, @meme.reload.skull_count

    @meme.laughs.create!(user: @user)
    delete meme_skull_url(@meme), headers: @headers
    assert_equal({ "laughed" => true, "laugh_count" => 1, "skulled" => false }, response.parsed_body)
  end

  test "the reaction can't be changed by a parameter" do
    post meme_laugh_url(@meme, reaction: "skulls"), headers: @headers

    assert_equal [ 1, 0 ], [ @meme.laughs.count, @meme.skulls.count ]
  end

  test "the author sees how many skulls the meme got" do
    @meme.skulls.create!(user: @user)

    post meme_laugh_url(@meme), headers: auth_headers_for(users(:ciclano))

    assert_equal 1, response.parsed_body["skull_count"]
  end

  test "can't give a skull to a meme the user can't see" do
    Block.create!(blocker: users(:ciclano), blocked: @user)

    post meme_skull_url(@meme), headers: @headers

    assert_response :not_found
    assert_equal 0, @meme.reload.skull_count
  end
end
