require "test_helper"

class CommentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @fulano = users(:fulano)
    @ciclano = users(:ciclano)
    @headers = auth_headers_for(@fulano)
    @meme = @ciclano.memes.create!(caption: "kkk")
  end

  test "requires a token" do
    get meme_comments_url(@meme)
    assert_response :unauthorized

    post meme_comments_url(@meme), params: { comment: { body: "oi" } }
    assert_response :unauthorized
  end

  test "comments and shows up in the list and in the meme's count" do
    create_comment " boa\r\ndemais "

    assert_response :created
    comment = response.parsed_body["comment"]
    assert_equal [ "boa\ndemais", nil, 0, true, false ], comment.values_at("body", "parent_id", "reply_count", "can_delete", "deleted")
    assert_equal "fulano", comment.dig("author", "username")
    assert_not comment["author"].key?("email")

    assert_equal [ comment ], list["comments"]
    get meme_url(@meme), headers: @headers
    assert_equal 1, response.parsed_body.dig("meme", "comment_count")
  end

  test "refuses an empty or too long comment" do
    [ " ", "a" * 1_001 ].each do |body|
      create_comment body
      assert_response :unprocessable_content
      assert response.parsed_body["errors"].key?("body")
    end
  end

  test "a reply to a reply joins the same conversation" do
    root = comment(@ciclano, "raiz")
    first = comment(@ciclano, "um", parent: root)

    create_comment "dois", parent_id: first.id

    assert_response :created
    assert_equal root.id, response.parsed_body.dig("comment", "parent_id")
    assert_equal [ [ "raiz", 2 ] ], list["comments"].map { |item| item.values_at("body", "reply_count") }
    assert_equal %w[ um dois ], bodies(parent: root.id)
  end

  test "can't reply to a comment from another meme" do
    other = @ciclano.memes.create!(caption: "outro").comments.create!(author: @ciclano, body: "oi")

    create_comment "oi", parent_id: other.id

    assert_response :not_found
  end

  test "pages root comments from the newest and replies from the oldest" do
    roots = 22.times.map { |i| comment(@ciclano, "r#{i}", created_at: i.minutes.ago) }
    22.times { |i| comment(@ciclano, "a#{i}", parent: roots.first, created_at: i.minutes.from_now) }

    page = list
    assert_equal 20, page["comments"].size
    assert_equal %w[ r20 r21 ], bodies(cursor: page["next_cursor"])
    assert_nil response.parsed_body["next_cursor"]

    page = list(parent: roots.first.id)
    assert_equal "a0", page["comments"].first["body"]
    assert_equal %w[ a20 a21 ], bodies(parent: roots.first.id, cursor: page["next_cursor"])

    get meme_comments_url(@meme, cursor: SecureRandom.uuid), headers: @headers
    assert_response :bad_request
  end

  test "keeps a deleted comment, without its content, only while it has replies" do
    root = comment(@fulano, "segredo")
    reply = comment(@ciclano, "resposta", parent: root)

    delete comment_url(root), headers: @headers
    assert_response :no_content
    item = list["comments"].sole
    assert_equal [ true, nil, nil, false, 1 ], item.values_at("deleted", "body", "author", "can_delete", "reply_count")

    reply.soft_delete
    assert_equal [], list["comments"]
  end

  test "the meme's author can delete any comment on it, others only their own" do
    theirs = comment(@ciclano, "dele")
    mine = comment(@fulano, "meu")

    delete comment_url(theirs), headers: @headers
    assert_response :not_found
    assert_not theirs.reload.deleted?

    delete comment_url(mine), headers: auth_headers_for(@ciclano)
    assert_response :no_content
    assert mine.reload.deleted?
  end

  test "hides both sides of a block, with the replies they got" do
    beltrano = User.create!(username: "beltrano", email: "beltrano@example.com", password: "password")
    root = comment(beltrano, "bloqueado")
    comment(@ciclano, "resposta ao bloqueado", parent: root)
    visible = comment(@ciclano, "visível")
    comment(beltrano, "resposta do bloqueado", parent: visible)

    [ [ @fulano, beltrano ], [ beltrano, @fulano ] ].each do |blocker, blocked|
      block = Block.create!(blocker:, blocked:)
      assert_equal [ [ "visível", 0 ] ], list["comments"].map { |item| item.values_at("body", "reply_count") }
      get meme_url(@meme), headers: @headers
      assert_equal 1, response.parsed_body.dig("meme", "comment_count")
      block.destroy!
    end
  end

  test "can't comment on a meme the user can't see" do
    Block.create!(blocker: @ciclano, blocked: @fulano)

    create_comment "oi"

    assert_response :not_found
    assert_equal 0, Comment.count
  end

  private
    def comment(author, body, **attributes)
      @meme.comments.create!(author:, body:, **attributes)
    end

    def create_comment(body, **attributes)
      post meme_comments_url(@meme), params: { comment: { body:, **attributes } }, headers: @headers, as: :json
    end

    def list(**query)
      get meme_comments_url(@meme, **query), headers: @headers
      assert_response :success
      response.parsed_body
    end

    def bodies(**query) = list(**query)["comments"].pluck("body")
end
