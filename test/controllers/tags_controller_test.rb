require "test_helper"

class TagsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @fulano = users(:fulano)
    @ciclano = users(:ciclano)
    @headers = auth_headers_for(@fulano)
  end

  test "requires a token" do
    [ tags_url, tag_url("futebol") ].each do |url|
      get url
      assert_response :unauthorized
    end
  end

  test "posts a meme with tags, joining spellings of the same one" do
    tag_meme @ciclano, "várzea"

    assert_difference "Tag.count", 1 do
      post memes_url, params: { meme: { caption: "gol", tags: [ "#VARZEA", " Gol_Contra ", "varzea", "" ] } }, headers: @headers, as: :json
    end

    assert_response :created
    expected = [ { "slug" => "gol_contra", "name" => "gol_contra" }, { "slug" => "varzea", "name" => "várzea" } ]
    assert_equal expected, response.parsed_body.dig("meme", "tags")
    get meme_url(response.parsed_body.dig("meme", "id")), headers: @headers
    assert_equal expected, response.parsed_body.dig("meme", "tags")
  end

  test "takes tags in a multipart post" do
    post memes_url, params: { meme: { caption: "gol", tags: [ "bola", "gol" ] } }, headers: @headers
    assert_equal %w[ bola gol ], response.parsed_body.dig("meme", "tags").pluck("slug")
  end

  test "refuses bad or too many tags, without creating any" do
    [ [ "a" ], [ "a" * 31 ], [ "dois nomes" ], [ "ok", "não!" ], [ "日本" ], %w[ aa bb cc dd ee ff ] ].each do |tags|
      assert_no_difference [ "Meme.count", "Tag.count" ] do
        post memes_url, params: { meme: { caption: "oi", tags: } }, headers: @headers, as: :json
      end
      assert_response :unprocessable_content
      assert_equal [ "tags" ], response.parsed_body["errors"].keys
    end
  end

  test "lists the memes with a tag, page by page" do
    memes = Array.new(MemesController::PAGE_SIZE + 1) { |n| tag_meme @ciclano, "gol", created_at: n.minutes.ago }
    tag_meme @ciclano, "outra"

    get memes_url(tag: "GOL"), headers: @headers
    assert_equal memes.first(MemesController::PAGE_SIZE).map(&:id), response.parsed_body["memes"].pluck("id")
    get memes_url(tag: "gol", before: response.parsed_body["next_cursor"]), headers: @headers
    assert_equal [ memes.last.id ], response.parsed_body["memes"].pluck("id")
  end

  test "lists this week's tags, the ones used by more people first" do
    3.times { tag_meme @ciclano, "sozinho" }
    tag_meme @ciclano, "galera"
    tag_meme @fulano, "galera"
    tag_meme @fulano, "velha", created_at: 8.days.ago
    tag_meme @fulano, "apagada", deleted_at: Time.current

    get tags_url, headers: @headers

    assert_equal [ [ "galera", 2 ], [ "sozinho", 3 ] ], counts
  end

  test "searches by how the tag starts, whatever its age, with wildcards as text" do
    tag_meme @ciclano, "várzea", created_at: 1.year.ago
    tag_meme @ciclano, "na_varzea"

    get tags_url(q: "#VÁR"), headers: @headers
    assert_equal [ [ "varzea", 1 ] ], counts

    get tags_url(q: "_"), headers: @headers
    assert_equal [], counts
  end

  test "shows a tag only when there is a meme the user can see" do
    tag_meme @ciclano, "várzea"
    get tag_url("Varzea"), headers: @headers
    assert_equal({ "slug" => "varzea", "name" => "várzea", "memes_count" => 1 }, response.parsed_body["tag"])

    Block.create!(blocker: @ciclano, blocked: @fulano)
    get tag_url("varzea"), headers: @headers
    assert_response :not_found
    get tags_url, headers: @headers
    assert_equal [], counts
  end

  private
    def counts = response.parsed_body["tags"].map { |tag| tag.values_at("slug", "memes_count") }

    def tag_meme(author, *tag_names, **attributes)
      author.memes.create!(caption: "meme", tag_names:, **attributes)
    end
end
