require "test_helper"

class RankingsControllerTest < ActionDispatch::IntegrationTest
  setup do
    # A Wednesday, in the middle of the month.
    travel_to Time.utc(2026, 11, 18, 15)
    @fulano = users(:fulano)
    @ciclano = users(:ciclano)
    @fans = 3.times.map { |n| create_user("fan#{n}") }
    @headers = auth_headers_for(@fulano)
  end

  test "requires a token" do
    get ranking_url
    assert_response :unauthorized
  end

  test "ranks authors by the laughs they got, with ties sharing a position" do
    beltrano = create_user("beltrano")
    laugh_at @ciclano, @fans
    laugh_at beltrano, @fans.first(1)
    laugh_at @fulano, @fans.first(1)

    get ranking_url, headers: @headers

    assert_response :success
    assert_equal [ [ "ciclano", 1, 3 ], [ "beltrano", 2, 1 ], [ "fulano", 2, 1 ] ], places
    assert_equal({ "position" => 2, "score" => 1 }, response.parsed_body["me"])
    assert_not response.parsed_body["users"].first.key?("email")
  end

  test "counts laughs by when they were given, from Monday in Brazil" do
    monday = Time.utc(2026, 11, 16, 3)
    meme = @ciclano.memes.create!(caption: "velho", created_at: 1.year.ago)
    meme.laughs.create!(user: @fans[0], created_at: monday)
    meme.laughs.create!(user: @fans[1], created_at: monday - 1.second)
    meme.laughs.create!(user: @fans[2], created_at: Time.utc(2026, 11, 1, 3) - 1.second)

    get ranking_url(period: "week"), headers: @headers
    assert_equal [ [ "ciclano", 1, 1 ] ], places

    get ranking_url(period: "month"), headers: @headers
    assert_equal [ [ "ciclano", 1, 2 ] ], places
  end

  test "leaves out own laughs, inactive accounts, and hidden or private memes" do
    laugh_at @ciclano, [ @ciclano, users(:banido) ]
    laugh_at users(:banido), @fans
    laugh_at @ciclano, @fans, deleted_at: Time.current
    laugh_at @ciclano, @fans, removed_at: Time.current
    laugh_at @ciclano, @fans, community: Community.create!(slug: "firma", name: "Firma", owner: @ciclano, is_private: true)

    get ranking_url, headers: @headers
    assert_equal [], places
    assert_nil response.parsed_body["me"]

    laugh_at @ciclano, @fans.first(1), community: Community.create!(slug: "aberta", name: "Aberta", owner: @ciclano)
    get ranking_url, headers: @headers
    assert_equal [ [ "ciclano", 1, 1 ] ], places
  end

  test "hides both sides of a block without moving the others up" do
    laugh_at @ciclano, @fans
    laugh_at @fulano, @fans.first(1)

    [ [ @fulano, @ciclano ], [ @ciclano, @fulano ] ].each do |blocker, blocked|
      block = Block.create!(blocker:, blocked:)
      get ranking_url, headers: @headers
      assert_equal [ [ "fulano", 2, 1 ] ], places
      block.destroy!
    end
  end

  test "tells the user's place outside the list" do
    Ranking::LIMIT.times { |n| laugh_at create_user("top#{n}"), @fans.first(2) }
    laugh_at @fulano, @fans.first(1)

    get ranking_url, headers: @headers

    assert_equal Ranking::LIMIT, places.size
    assert_not_includes places.map(&:first), "fulano"
    assert_equal({ "position" => Ranking::LIMIT + 1, "score" => 1 }, response.parsed_body["me"])
  end

  test "refuses an unknown period" do
    get ranking_url(period: "year"), headers: @headers
    assert_response :bad_request
  end

  private
    def places = response.parsed_body["users"].map { |user| user.values_at("username", "position", "score") }

    def laugh_at(author, people, **attributes)
      meme = author.memes.create!(caption: "meme", **attributes)
      people.each { |user| meme.laughs.create!(user:) }
    end

    def create_user(username)
      User.create!(username:, email: "#{username}@example.com", password: "password")
    end
end
