class NotificationsController < ApplicationController
  PAGE_SIZE = 20
  EXCERPT = 140

  # Most recent first. To get the next page, send `next_cursor` back as
  # `before`. Listing doesn't mark as read: for that, send `listed_at` to `read`.
  def index
    listed_at = Time.current
    groups = current_user.notifications.visible_to(current_user).grouped

    if params[:before].present?
      time, id = params[:before].to_s.split("_", 2)
      time = parse_time(time)
      return render json: { error: "invalid_cursor" }, status: :bad_request unless time && id.to_s.match?(/\A\h{8}(-\h{4}){3}-\h{12}\z/)
      groups = groups.where("(groups.latest_at, groups.group_id) < (?, ?)", time, id)
    end

    # One extra row tells whether there is a next page.
    groups = groups.select("groups.*, groups.group_id AS id, groups.latest_at AS created_at")
      .order("groups.latest_at DESC, groups.group_id DESC")
      .preload(:target, actor: { avatar_attachment: :blob }).limit(PAGE_SIZE + 1).to_a
    page = groups.first(PAGE_SIZE)

    render json: {
      notifications: notifications_json(page),
      next_cursor: ("#{page.last.created_at.iso8601(6)}_#{page.last.id}" if groups.size > PAGE_SIZE),
      listed_at: listed_at.iso8601(6)
    }
  end

  def unread_count
    render json: { count: current_user.notifications.unread.visible_to(current_user).grouped.count }
  end

  # Marks everything up to `until`, so what arrived after the list was loaded
  # stays unread.
  def read
    time = parse_time(params[:until])
    return render json: { error: "invalid_time" }, status: :bad_request unless time

    current_user.notifications.unread.where(created_at: ..time).update_all(read_at: Time.current)
    head :no_content
  end

  private
    def parse_time(text)
      Time.iso8601(text.to_s)
    rescue ArgumentError
      nil
    end

    def notifications_json(notifications)
      comments = notifications.map(&:target).grep(Comment)
      preload comments, :meme
      preload notifications.filter_map { |notification| meme_of(notification) }.uniq, media: { file_attachment: :blob }

      notifications.map do |notification|
        meme = meme_of(notification)
        notification.as_json(only: %i[ id type created_at ]).merge(
          unread: notification.unread,
          actor: user_json(notification.actor),
          others_count: notification.total - 1,
          meme: meme && { id: meme.id, caption: meme.caption&.truncate(EXCERPT), image_url: (url_for(meme.media.first.file) if meme.media.any?) },
          comment: (notification.target.body.truncate(EXCERPT) if notification.target.is_a?(Comment))
        )
      end
    end

    def meme_of(notification)
      notification.target.is_a?(Comment) ? notification.target.meme : notification.target
    end

    def preload(records, associations)
      ActiveRecord::Associations::Preloader.new(records:, associations:).call
    end
end
