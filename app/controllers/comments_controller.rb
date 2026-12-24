class CommentsController < ApplicationController
  PAGE_SIZE = 20

  rate_limit to: 120, within: 1.hour, by: -> { current_user.id }, only: :create, with: -> { render json: { error: "too_many_requests" }, status: :too_many_requests }

  before_action :set_meme, except: :destroy

  # Root comments, most recent first. With `parent`, the replies to it, oldest
  # first. To get the next page, send `next_cursor` back as `cursor`.
  def index
    if params[:parent].present?
      comments = @meme.comments.visible_to(current_user).where(parent_id: params[:parent].to_s).order(:created_at, :id)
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

    render json: { comments: comments_json(page), next_cursor: (page.last.id if comments.size > PAGE_SIZE) }
  end

  # `comment[parent_id]` can be any comment: a reply to a reply joins the same
  # conversation.
  def create
    attributes = params.expect(comment: [ :body, :parent_id ])
    comment = @meme.comments.new(author: current_user, body: attributes[:body])
    if attributes[:parent_id].present?
      replied = @meme.comments.visible_to(current_user).find(attributes[:parent_id])
      comment.parent_id = replied.parent_id || replied.id
      comment.replied_to = replied
    end

    if comment.save
      render json: { comment: comments_json([ comment ]).first }, status: :created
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

    def comments_json(comments)
      reply_counts = Comment.visible_to(current_user).where(parent_id: comments.map(&:id)).group(:parent_id).count

      comments.map do |comment|
        comment.as_json(only: %i[ id parent_id created_at ]).merge(
          deleted: comment.deleted?,
          body: (comment.body unless comment.deleted?),
          author: (user_json(comment.author) unless comment.deleted?),
          reply_count: reply_counts.fetch(comment.id, 0),
          can_delete: !comment.deleted? && [ comment.author_id, @meme.author_id ].include?(current_user.id)
        )
      end
    end
end
