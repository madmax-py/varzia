require "test_helper"

class MemesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @fulano = users(:fulano)
    @ciclano = users(:ciclano)
    @headers = auth_headers_for(@fulano)
  end

  test "requires a token" do
    get memes_url
    assert_response :unauthorized

    post memes_url, params: { meme: { caption: "oi" } }
    assert_response :unauthorized
  end

  test "posts a text meme" do
    post memes_url, params: { meme: { caption: "Quando o VAR anula o gol" } }, headers: @headers, as: :json

    assert_response :created
    meme = response.parsed_body["meme"]
    assert_equal "Quando o VAR anula o gol", meme["caption"]
    assert_equal 0, meme["laugh_count"]
    assert_equal false, meme["laughed"]
    assert_equal [], meme["media"]
    assert_equal "fulano", meme.dig("author", "username")
    assert_not meme["author"].key?("email")
  end

  test "posts a carousel, keeping the order, types and dimensions" do
    post_meme media: [ { file: upload("meme.png"), alt_text: "Amarelo" }, { file: upload("meme.gif") }, { file: upload("meme.jpg"), alt_text: "Vermelho" } ]

    assert_response :created
    media = response.parsed_body.dig("meme", "media")
    assert_equal %w[ image gif image ], media.pluck("media_type")
    assert_equal [ [ 40, 30 ], [ 20, 20 ], [ 30, 40 ] ], media.map { |item| item.values_at("width", "height") }
    assert_equal [ "Amarelo", nil, "Vermelho" ], media.pluck("alt_text")

    get media.first["url"]
    follow_redirect!
    assert_response :success
    assert_equal file_fixture("meme.png").binread, response.body.b
  end

  test "refuses an empty meme" do
    post memes_url, params: { meme: { caption: " " } }, headers: @headers, as: :json

    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("caption")
  end

  test "refuses a file that is not an image, whatever its name says" do
    assert_no_difference [ "Meme.count", "ActiveStorage::Blob.count" ] do
      post_meme media: [ { file: upload("meme.png") }, { file: upload("fake.png") } ]
    end

    assert_response :unprocessable_content
    assert_equal [ "media[1].file" ], response.parsed_body["errors"].keys
  end

  test "refuses media without an uploaded file" do
    post memes_url, params: { meme: { media: [ { file: "nao-e-arquivo" } ] } }, headers: @headers, as: :json

    assert_response :unprocessable_content
    assert_equal [ "media[0].file" ], response.parsed_body["errors"].keys
  end

  test "refuses more than 10 files" do
    post_meme media: Array.new(11) { { file: upload("meme.png") } }

    assert_response :unprocessable_content
    assert response.parsed_body["errors"].key?("media")
  end

  test "refuses files over the size limit" do
    original = MemeMedia::MAX_FILE_SIZE
    silence_warnings { MemeMedia.const_set(:MAX_FILE_SIZE, 10) }
    post_meme media: [ { file: upload("meme.png") } ]

    assert_response :unprocessable_content
  ensure
    silence_warnings { MemeMedia.const_set(:MAX_FILE_SIZE, original) }
  end

  test "paginates the feed from newest to oldest without gaps or repeats" do
    # Same timestamp on purpose: the id breaks the tie.
    freeze_time { 45.times { |i| @ciclano.memes.create!(caption: "meme #{i}") } }

    pages = []
    cursor = nil
    loop do
      get memes_url, params: { before: cursor }.compact, headers: @headers
      assert_response :success
      pages << response.parsed_body["memes"].pluck("id")
      cursor = response.parsed_body["next_cursor"]
      break if cursor.nil?
    end

    assert_equal [ 20, 20, 5 ], pages.map(&:size)
    assert_equal Meme.recent.ids, pages.flatten
  end

  test "refuses an unknown cursor" do
    get memes_url, params: { before: "nada" }, headers: @headers

    assert_response :bad_request
  end

  test "does not run more queries when the feed has more memes" do
    post_meme media: [ { file: upload("meme.png") } ]
    get memes_url, headers: @headers
    few = count_queries { get memes_url, headers: @headers }

    3.times { post_meme media: [ { file: upload("meme.png") }, { file: upload("meme.gif") } ] }
    many = count_queries { get memes_url, headers: @headers }

    assert_equal few, many
  end

  test "feed marks the memes the user laughed at" do
    laughed = @ciclano.memes.create!(caption: "bom")
    other = @ciclano.memes.create!(caption: "ruim")
    laughed.laughs.create!(user: @fulano)
    other.laughs.create!(user: @ciclano)

    get memes_url, headers: @headers

    assert_equal({ laughed.id => true, other.id => false }, response.parsed_body["memes"].to_h { |meme| meme.values_at("id", "laughed") })
  end

  test "hides deleted, moderated and blocked memes, on both sides of a block" do
    beltrano = User.create!(username: "beltrano", email: "beltrano@example.com", password: "password")
    hidden = [
      @fulano.memes.create!(caption: "apagado", deleted_at: Time.current),
      @fulano.memes.create!(caption: "removido", removed_at: Time.current),
      @ciclano.memes.create!(caption: "bloqueei"),
      beltrano.memes.create!(caption: "me bloqueou")
    ]
    Block.create!(blocker: @fulano, blocked: @ciclano)
    Block.create!(blocker: beltrano, blocked: @fulano)
    visible = @fulano.memes.create!(caption: "aparece")

    assert_feed [ visible ]
    hidden.each { |meme| assert_not_found { get meme_url(meme), headers: @headers } }
  end

  test "only members see memes from private communities" do
    open = Community.create!(slug: "aberta", name: "Aberta", owner: @ciclano)
    closed = Community.create!(slug: "fechada", name: "Fechada", owner: @ciclano, is_private: true)
    open_meme = @ciclano.memes.create!(caption: "aberto", community: open)
    closed_meme = @ciclano.memes.create!(caption: "fechado", community: closed)

    assert_feed [ open_meme ]
    assert_not_found { get meme_url(closed_meme), headers: @headers }

    closed.members.create!(user: @fulano)
    assert_feed [ closed_meme, open_meme ]
  end

  test "shows a meme" do
    meme = @ciclano.memes.create!(caption: "oi")

    get meme_url(meme), headers: @headers

    assert_response :success
    assert_equal meme.id, response.parsed_body.dig("meme", "id")
  end

  test "answers 404 for unknown or malformed ids" do
    assert_not_found { get meme_url(SecureRandom.uuid), headers: @headers }
    assert_not_found { get meme_url("nada"), headers: @headers }
  end

  test "deletes only the user's own memes" do
    mine = @fulano.memes.create!(caption: "meu")
    other = @ciclano.memes.create!(caption: "dele")

    delete meme_url(mine), headers: @headers
    assert_response :no_content
    assert mine.reload.deleted?

    assert_not_found { delete meme_url(other), headers: @headers }
    assert_not other.reload.deleted?
  end

  test "lists only people the user follows" do
    theirs = @ciclano.memes.create!(caption: "dele")
    @fulano.memes.create!(caption: "meu")

    get memes_url(feed: "following"), headers: @headers
    assert_equal [], response.parsed_body["memes"]

    Follow.create!(follower: @fulano, followed: @ciclano)
    get memes_url(feed: "following"), headers: @headers
    assert_equal [ theirs.id ], response.parsed_body["memes"].pluck("id")
  end

  test "features this week's memes with the most laughs first" do
    good = @ciclano.memes.create!(caption: "bom", laugh_count: 5)
    best = @ciclano.memes.create!(caption: "melhor", laugh_count: 9, created_at: 6.days.ago)
    tied = @ciclano.memes.create!(caption: "empatado", laugh_count: 5, created_at: 1.day.ago)
    @ciclano.memes.create!(caption: "velho", laugh_count: 50, created_at: 8.days.ago)
    @ciclano.memes.create!(caption: "sem risada")
    @ciclano.memes.create!(caption: "apagado", laugh_count: 50, deleted_at: Time.current)

    get memes_url(feed: "featured"), headers: @headers

    assert_equal [ best, good, tied ].map(&:id), response.parsed_body["memes"].pluck("id")
    assert_nil response.parsed_body["next_cursor"]
  end

  test "skulls push a meme down the featured list, and out of it" do
    buried = @ciclano.memes.create!(caption: "enterrado", laugh_count: 9, skull_count: 7)
    good = @ciclano.memes.create!(caption: "bom", laugh_count: 5)
    @ciclano.memes.create!(caption: "morto", laugh_count: 3, skull_count: 3)

    get memes_url(feed: "featured"), headers: @headers

    assert_equal [ good, buried ].map(&:id), response.parsed_body["memes"].pluck("id")
    assert_equal 9, response.parsed_body["memes"].last["laugh_count"]
  end

  test "only the author knows how many skulls a meme has" do
    mine = @fulano.memes.create!(caption: "meu", laugh_count: 1, skull_count: 2)
    theirs = @ciclano.memes.create!(caption: "dele", laugh_count: 1, skull_count: 2)

    get meme_url(mine), headers: @headers
    assert_equal 2, response.parsed_body["meme"]["skull_count"]

    get meme_url(theirs), headers: @headers
    assert_not response.parsed_body["meme"].key?("skull_count")
  end

  test "paginates the featured memes even when the last one listed changes its count" do
    # Many ties on purpose: the date and the id break them.
    freeze_time { 45.times { |i| @ciclano.memes.create!(caption: "meme #{i}", laugh_count: 1 + i / 10) } }
    expected = Meme.featured.ids

    get memes_url(feed: "featured"), headers: @headers
    first = response.parsed_body
    Meme.find(first["memes"].last["id"]).update!(laugh_count: 100)
    get memes_url(feed: "featured", before: first["next_cursor"]), headers: @headers
    second = response.parsed_body
    get memes_url(feed: "featured", before: second["next_cursor"]), headers: @headers
    third = response.parsed_body

    assert_equal expected, [ first, second, third ].flat_map { |page| page["memes"].pluck("id") }
    assert_nil third["next_cursor"]
  end

  test "refuses a cursor from another feed" do
    meme = @ciclano.memes.create!(caption: "oi", laugh_count: 1)

    get memes_url(feed: "featured", before: meme.id), headers: @headers
    assert_response :bad_request

    get memes_url(feed: "featured", before: "1:#{meme.id}"), headers: @headers
    assert_response :bad_request

    get memes_url(before: "1:#{meme.id}"), headers: @headers
    assert_response :bad_request
  end

  test "lists one author's memes" do
    theirs = @ciclano.memes.create!(caption: "dele")
    @fulano.memes.create!(caption: "meu")

    get memes_url(author: "ciclano"), headers: @headers
    assert_equal [ theirs.id ], response.parsed_body["memes"].pluck("id")

    get memes_url(author: "ninguem"), headers: @headers
    assert_response :not_found
  end

  private
    def upload(name)
      file_fixture_upload(name, "image/png")
    end

    def post_meme(**attributes)
      post memes_url, params: { meme: attributes }, headers: @headers
    end

    def assert_feed(memes)
      get memes_url, headers: @headers
      assert_equal memes.map(&:id), response.parsed_body["memes"].pluck("id")
    end

    def assert_not_found
      yield
      assert_response :not_found
      assert_equal "not_found", response.parsed_body["error"]
    end

    def count_queries(&)
      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name].in?([ "SCHEMA", "TRANSACTION" ]) }
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
      count
    end
end
