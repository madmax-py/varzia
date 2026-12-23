require "test_helper"

class UsersControllerTest < ActionDispatch::IntegrationTest
  setup do
    @fulano = users(:fulano)
    @ciclano = users(:ciclano)
    @headers = auth_headers_for(@fulano)
  end

  test "requires a token" do
    [ users_url, user_url("ciclano") ].each do |url|
      get url
      assert_response :unauthorized
    end
  end

  test "shows a public profile with its counts" do
    @ciclano.memes.create!(caption: "um").laughs.create!(user: @fulano)
    @ciclano.memes.create!(caption: "apagado", deleted_at: Time.current)
    Follow.create!(follower: @fulano, followed: @ciclano)
    Follow.create!(follower: users(:banido), followed: @ciclano)

    get user_url("CICLANO"), headers: @headers

    assert_response :success
    user = response.parsed_body["user"]
    assert_equal "ciclano", user["username"]
    assert_equal [ true, 1, 0, 1, 1 ], user.values_at("following", "followers_count", "following_count", "memes_count", "laughs_count")
    assert_not user.key?("email")
    assert_not user.key?("status")
  end

  test "hides banned accounts and both sides of a block" do
    get user_url("banido"), headers: @headers
    assert_response :not_found

    [ [ @fulano, @ciclano ], [ @ciclano, @fulano ] ].each do |blocker, blocked|
      block = Block.create!(blocker:, blocked:)
      get user_url("ciclano"), headers: @headers
      assert_response :not_found
      get users_url(q: "ciclano"), headers: @headers
      assert_equal [], usernames
      block.destroy!
    end
  end

  test "searches by username or name, usernames that start with it first" do
    create_user "acicla", display_name: "Alguém"
    create_user "beltrano", display_name: "Rei do CICLA"
    Follow.create!(follower: @fulano, followed: @ciclano)

    get users_url(q: " @cicla "), headers: @headers

    assert_equal %w[ ciclano acicla beltrano ], usernames
    assert_equal [ true, false, false ], response.parsed_body["users"].pluck("following")
  end

  test "treats wildcards in the search as text" do
    get users_url(q: "%"), headers: @headers

    assert_equal [], usernames
  end

  test "suggests who made people laugh lately and isn't followed yet" do
    top = create_user("top")
    old = create_user("old")
    followed = create_user("followed")
    create_user("quiet")
    @ciclano.memes.create!(caption: "a", laugh_count: 2)
    @fulano.memes.create!(caption: "meu", laugh_count: 50)
    top.memes.create!(caption: "b", laugh_count: 3)
    top.memes.create!(caption: "c", laugh_count: 3)
    old.memes.create!(caption: "d", laugh_count: 99, created_at: 2.months.ago)
    followed.memes.create!(caption: "e", laugh_count: 99)
    Follow.create!(follower: @fulano, followed:)

    get users_url, headers: @headers

    assert_equal %w[ top ciclano ], usernames
  end

  private
    def usernames = response.parsed_body["users"].pluck("username")

    def create_user(username, **attributes)
      User.create!(username:, email: "#{username}@example.com", password: "password", **attributes)
    end
end
