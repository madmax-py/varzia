require "test_helper"

class MeControllerTest < ActionDispatch::IntegrationTest
  test "returns the current user with private fields" do
    get me_url, headers: auth_headers_for(users(:fulano))

    assert_response :success
    user = response.parsed_body["user"]
    assert_equal "fulano@example.com", user["email"]
    assert_not user.key?("password_hash")
  end

  test "requires a token" do
    get me_url

    assert_response :unauthorized
    assert_equal 'Bearer realm="Application"', response.headers["WWW-Authenticate"]
  end

  test "rejects an invalid token" do
    get me_url, headers: { "Authorization" => "Bearer nao-existe" }

    assert_response :unauthorized
  end

  test "blocks a session whose user was banned after login" do
    user = users(:fulano)
    headers = auth_headers_for(user)
    user.banned!

    get me_url, headers: headers

    assert_response :forbidden
    assert_equal "account_banned", response.parsed_body["error"]
  end

  test "tracks when the session was last used" do
    user = users(:fulano)
    headers = auth_headers_for(user)

    get me_url, headers: headers

    assert_not_nil user.sessions.last.last_used_at
  end

  test "edits the name and bio, treating blank as none" do
    user = users(:fulano)

    patch me_url, params: { user: { display_name: " Fulano da Silva ", bio: "Zagueiro" } }, headers: auth_headers_for(user), as: :json
    assert_response :success
    assert_equal [ "Fulano da Silva", "Zagueiro" ], response.parsed_body["user"].values_at("display_name", "bio")

    patch me_url, params: { user: { display_name: " " } }, headers: auth_headers_for(user), as: :json
    assert_nil user.reload.display_name
    assert_equal "Zagueiro", user.bio
  end

  test "ignores fields that can't be edited here" do
    user = users(:fulano)

    patch me_url, params: { user: { bio: "oi", status: "banned", email: "x@example.com", username: "outro" } }, headers: auth_headers_for(user), as: :json

    assert_response :success
    assert_equal [ "active", "fulano@example.com", "fulano" ], user.reload.values_at(:status, :email, :username)
  end

  test "counts a line break from a browser as one character" do
    patch me_url, params: { user: { bio: "a\r\n" * 149 + "ab" } }, headers: auth_headers_for(users(:fulano)), as: :json

    assert_response :success
    assert_equal 300, response.parsed_body.dig("user", "bio").length
  end

  test "refuses a name or bio that is too long" do
    patch me_url, params: { user: { display_name: "a" * 51, bio: "a" * 301 } }, headers: auth_headers_for(users(:fulano)), as: :json

    assert_response :unprocessable_content
    assert_equal %w[ bio display_name ], response.parsed_body["errors"].keys.sort
  end

  test "sets and removes the picture, which shows up next to the memes" do
    user = users(:fulano)
    headers = auth_headers_for(user)
    user.memes.create!(caption: "oi")

    patch me_url, params: { user: { avatar: fixture_file_upload("meme.png") } }, headers: headers
    assert_response :success
    url = response.parsed_body.dig("user", "avatar_url")
    get url
    follow_redirect!
    assert_equal file_fixture("meme.png").binread, response.body.b

    get memes_url, headers: headers
    assert_equal url, response.parsed_body.dig("memes", 0, "author", "avatar_url")

    patch me_url, params: { user: { remove_avatar: "1" } }, headers: headers
    assert_nil response.parsed_body.dig("user", "avatar_url")
    assert_not user.reload.avatar.attached?
  end

  test "refuses a picture that isn't an accepted image and keeps the old one" do
    user = users(:fulano)
    headers = auth_headers_for(user)
    patch me_url, params: { user: { avatar: fixture_file_upload("meme.png") } }, headers: headers
    blob_id = user.reload.avatar.blob_id

    [ fixture_file_upload("fake.png"), fixture_file_upload("meme.gif"), "texto" ].each do |avatar|
      patch me_url, params: { user: { avatar: } }, headers: headers
      assert_response :unprocessable_content
      assert_equal [ "avatar" ], response.parsed_body["errors"].keys
    end
    assert_equal blob_id, user.reload.avatar.blob_id
  end
end
