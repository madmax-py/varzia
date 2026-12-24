require "test_helper"

class NotificationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @fulano = users(:fulano)
    @ciclano = users(:ciclano)
    @headers = auth_headers_for(@fulano)
    @meme = @fulano.memes.create!(caption: "meu meme")
  end

  test "requires a token" do
    get notifications_url
    assert_response :unauthorized
    get unread_count_notifications_url
    assert_response :unauthorized
    post read_notifications_url
    assert_response :unauthorized
  end

  test "joins the laughs at a meme and keeps the others apart" do
    beltrano = create_user("beltrano")
    as(@ciclano) { |headers| post meme_laugh_url(@meme), headers: }
    as(beltrano) { |headers| post meme_laugh_url(@meme), headers: }
    as(@ciclano) { |headers| post meme_comments_url(@meme), params: { comment: { body: "kkkk" } }, headers: }
    as(@ciclano) { |headers| post user_follow_url("fulano"), headers: }

    list = notifications
    assert_equal [ [ "follow", "ciclano", 0 ], [ "comment", "ciclano", 0 ], [ "laugh", "beltrano", 1 ] ], summary(list)
    assert_equal [ nil, "kkkk", nil ], list.pluck("comment")
    assert_equal [ nil, @meme.id, @meme.id ], list.map { |item| item.dig("meme", "id") }
    assert list.all? { |item| item["unread"] }
    assert_not list.first["actor"].key?("email")
    assert_equal 3, unread_count
  end

  test "taking back a laugh or a follow takes back the notification" do
    as(@ciclano) do |headers|
      post meme_laugh_url(@meme), headers: headers
      post user_follow_url("fulano"), headers: headers
      delete user_follow_url("fulano"), headers: headers
      # A skull replaces the laugh and says nothing.
      post meme_skull_url(@meme), headers: headers
    end

    assert_equal [], notifications
    assert_equal 0, Notification.count
  end

  test "says nothing about what the user did, nor twice about the same follow" do
    post meme_laugh_url(@meme), headers: @headers
    post meme_comments_url(@meme), params: { comment: { body: "eu" } }, headers: @headers
    2.times { as(@ciclano) { |headers| post user_follow_url("fulano"), headers: } }

    assert_equal [ [ "follow", "ciclano", 0 ] ], summary(notifications)
  end

  test "a reply goes to who was answered, and the meme's author hears once" do
    beltrano = create_user("beltrano")
    root = @meme.comments.create!(author: @fulano, body: "raiz")
    reply = as(@ciclano) { |headers| comment_on(@meme, "resposta", root.id, headers) }
    as(beltrano) { |headers| comment_on(@meme, "tréplica", reply, headers) }

    assert_equal [ [ "comment", "beltrano", 0 ], [ "reply", "ciclano", 0 ] ], summary(notifications)
    assert_equal [ [ "reply", "beltrano", 0 ] ], summary(notifications(auth_headers_for(@ciclano)))
  end

  test "marks as read only what was already listed" do
    @meme.laughs.create!(user: @ciclano)
    get notifications_url, headers: @headers
    listed_at = response.parsed_body["listed_at"]
    travel 1.minute
    @ciclano.active_follows.create!(followed: @fulano)

    post read_notifications_url, params: { until: listed_at }, headers: @headers, as: :json
    assert_response :no_content
    assert_equal 1, unread_count
    assert_equal [ true, false ], notifications.pluck("unread")

    # A new laugh brings the whole group back.
    travel 1.minute
    @meme.laughs.create!(user: create_user("beltrano"))
    assert_equal 2, unread_count
    assert_equal [ [ "laugh", "beltrano", 1 ], [ "follow", "ciclano", 0 ] ], summary(notifications)
    assert_equal [ 0, 3 ], [ @ciclano.notifications.count, @fulano.notifications.count ]

    post read_notifications_url, params: { until: "ontem" }, headers: @headers, as: :json
    assert_response :bad_request
  end

  test "hides what can't be seen anymore" do
    other = @fulano.memes.create!(caption: "outro")
    other.laughs.create!(user: @ciclano)
    comment = @meme.comments.create!(author: @ciclano, body: "oi")
    @ciclano.active_follows.create!(followed: @fulano)
    travel_to(31.days.ago) { @meme.laughs.create!(user: @ciclano) }
    assert_equal 3, unread_count

    other.soft_delete
    comment.soft_delete
    assert_equal %w[ follow ], notifications.pluck("type")

    [ [ @fulano, @ciclano ], [ @ciclano, @fulano ] ].each do |blocker, blocked|
      block = Block.create!(blocker:, blocked:)
      assert_equal [ [], 0 ], [ notifications, unread_count ]
      block.destroy!
    end
    @ciclano.banned!
    assert_equal [ [], 0 ], [ notifications, unread_count ]
  end

  test "paginates, even between ones from the same moment" do
    freeze_time
    memes = Array.new(NotificationsController::PAGE_SIZE + 3) { |n| @fulano.memes.create!(caption: "meme #{n}") }
    memes.each { |meme| meme.laughs.create!(user: @ciclano) }

    get notifications_url, headers: @headers
    first = response.parsed_body
    get notifications_url(before: first["next_cursor"]), headers: @headers
    second = response.parsed_body

    assert_equal NotificationsController::PAGE_SIZE, first["notifications"].size
    assert_equal memes.map(&:id).sort, (first["notifications"] + second["notifications"]).pluck("id").sort
    assert_nil second["next_cursor"]

    [ "x", "#{Time.current.iso8601}_x", "x_#{memes.first.id}" ].each do |before|
      get notifications_url(before:), headers: @headers
      assert_response :bad_request
    end
  end

  test "shows the first image of the meme" do
    post memes_url, params: { meme: { media: [ { file: file_fixture_upload("meme.png", "image/png") } ] } }, headers: @headers
    Meme.find(response.parsed_body.dig("meme", "id")).laughs.create!(user: @ciclano)

    assert_match %r{\Ahttp.*meme\.png\z}, notifications.first.dig("meme", "image_url")
  end

  private
    def notifications(headers = @headers)
      get notifications_url, headers: headers
      assert_response :success
      response.parsed_body["notifications"]
    end

    def unread_count
      get unread_count_notifications_url, headers: @headers
      response.parsed_body["count"]
    end

    def summary(list) = list.map { |item| [ item["type"], item.dig("actor", "username"), item["others_count"] ] }

    def as(user) = yield(auth_headers_for(user))

    def comment_on(meme, body, parent_id, headers)
      post meme_comments_url(meme), params: { comment: { body:, parent_id: } }, headers: headers
      response.parsed_body.dig("comment", "id")
    end

    def create_user(username)
      User.create!(username:, email: "#{username}@example.com", password: "password")
    end
end
