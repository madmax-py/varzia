class CommentsController < ApplicationController
  PAGE_SIZE = 20
  PREVIEW_SIZE = 5

  rate_limit to: 120, within: 1.hour, by: -> { current_user.id }, only: :create, with: -> { render json: { error: "too_many_requests" }, status: :too_many_requests }

  before_action :set_meme, except: :destroy

  # Root comments, most recent first, each with its first replies. With `parent`
  # (a root), everything under it, oldest first: a comment always comes after the
  # one it answers. Deleted replies come too, since others may hang from them.
  # To get the next page, send `next_cursor` back as `cursor`.
  def index
    if params[:parent].present?
      comments = @meme.comments.unblocked_for(current_user).where(root_id: params[:parent].to_s).order(:created_at, :id)
      comparison = ">"
    else
      comments = @meme.comments.threads_for(current_user).order(created_at: :desc, id: :desc)
      comparison = "<"
    end

    if params[:cursor].present?
      # Not limited to visible comments: the cursor may have been deleted meanwhile.
      cursor = @meme.comments.find_by(id: params[:cursor].to_s)
      return render json: { error: "invalid_cursor" }, status: :bad_request unless cursor
      comments = comments.where("(comments.created_at, comments.id) #{comparison} (?, ?)", cursor.created_at, cursor.id)
    end

    # One extra row tells whether there is a next page.
    comments = comments.includes(author: { avatar_attachment: :blob }).limit(PAGE_SIZE + 1).to_a
    page = comments.first(PAGE_SIZE)

    json = params[:parent].present? ? page.map { |comment| comment_json(comment) } : roots_json(page)

    render json: { comments: json, next_cursor: (page.last.id if comments.size > PAGE_SIZE) }
  end

  # `comment[parent_id]` is the comment being answered, at any depth.
  def create
    attributes = params.expect(comment: [ :body, :parent_id ])
    comment = @meme.comments.new(author: current_user, body: attributes[:body])
    comment.parent = @meme.comments.visible_to(current_user).find(attributes[:parent_id]) if attributes[:parent_id].present?

    if comment.save
      render json: { comment: comment.root_id ? comment_json(comment) : roots_json([ comment ]).first }, status: :created
    else
      render json: { errors: comment.errors }, status: :unprocessable_content
    end
  end

  # For who wrote it and for the author of the meme.
  def destroy
    comment = Comment.visible.find(params[:id])
    allowed = comment.author_id == current_user.id || comment.meme.author_id == current_user.id
    raise ActiveRecord::RecordNotFound unless allowed

    comment.soft_delete
    head :no_content
  end

  private
    def set_meme
      @meme = Meme.visible_to(current_user).find(params[:meme_id])
    end

    # `reply_count` covers the whole conversation. `replies` is only the start
    # of it; for the rest, send the last one's id as `cursor` along with `parent`.
    def roots_json(roots)
      conversations = @meme.comments.unblocked_for(current_user).where(root_id: roots.map(&:id))
      reply_counts = conversations.visible.group(:root_id).count
      ranked = conversations.select("comments.*, ROW_NUMBER() OVER (PARTITION BY root_id ORDER BY created_at, id) AS place")
      replies = Comment.from(ranked, :comments).where("place <= ?", PREVIEW_SIZE).order(:created_at, :id)
        .includes(author: { avatar_attachment: :blob }).group_by(&:root_id)

      roots.map do |root|
        comment_json(root).merge(
          reply_count: reply_counts.fetch(root.id, 0),
          replies: replies.fetch(root.id, []).map { |reply| comment_json(reply) }
        )
      end
    end

    def comment_json(comment)
      comment.as_json(only: %i[ id parent_id root_id created_at ]).merge(
        deleted: comment.deleted?,
        body: (comment.body unless comment.deleted?),
        author: (user_json(comment.author) unless comment.deleted?),
        can_delete: !comment.deleted? && [ comment.author_id, @meme.author_id ].include?(current_user.id)
      )
    end
end
