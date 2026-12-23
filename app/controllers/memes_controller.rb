class MemesController < ApplicationController
  PAGE_SIZE = 20

  rate_limit to: 30, within: 1.hour, by: -> { current_user.id }, only: :create, with: -> { render json: { error: "too_many_requests" }, status: :too_many_requests }

  # Most recent first. To get the next page, send `next_cursor` back as `before`.
  # `feed=following` keeps only people the user follows, `feed=featured` lists
  # this week's memes by laughs minus skulls, and `author` (a username) keeps only
  # that person's memes.
  def index
    featured = params[:feed] == "featured"
    memes = Meme.visible_to(current_user)
    memes = featured ? memes.featured : memes.recent
    memes = memes.where(author_id: current_user.active_follows.select(:followed_id)) if params[:feed] == "following"
    memes = memes.where(author: User.visible_to(current_user).find_by!(username: params[:author].to_s)) if params[:author].present?

    if params[:before].present?
      # Not limited to visible memes: the cursor may have been deleted meanwhile.
      id, score = featured ? read_featured_cursor(params[:before].to_s) : params[:before].to_s
      cursor = Meme.find_by(id:)
      return render json: { error: "invalid_cursor" }, status: :bad_request unless cursor
      memes = featured ? memes.ranked_below(cursor, score) : memes.older_than(cursor)
    end

    # One extra row tells whether there is a next page.
    memes = memes.includes(author: { avatar_attachment: :blob }, media: { file_attachment: :blob }).limit(PAGE_SIZE + 1).to_a
    page = memes.first(PAGE_SIZE)

    if memes.size > PAGE_SIZE
      last = page.last
      next_cursor = featured ? featured_cursor(last) : last.id
    end

    render json: { memes: memes_json(page), next_cursor: }
  end

  def show
    meme = Meme.visible_to(current_user).find(params[:id])
    render json: { meme: memes_json([ meme ]).first }
  end

  # Multipart when there are files: `meme[caption]` and, for each file in
  # order, `meme[media][][file]` followed by an optional `meme[media][][alt_text]`.
  def create
    attributes = params.expect(meme: [ :caption, media: [ [ :file, :alt_text ] ] ])
    meme = current_user.memes.new(caption: attributes[:caption])
    Array(attributes[:media]).each_with_index do |item, position|
      meme.media.build(position:, alt_text: item[:alt_text], upload: item[:file])
    end

    if meme.save
      render json: { meme: memes_json([ meme ]).first }, status: :created
    else
      render json: { errors: meme.errors }, status: :unprocessable_content
    end
  end

  def destroy
    current_user.memes.visible.find(params[:id]).soft_delete
    head :no_content
  end

  private
    # Encrypted: the score would tell how many skulls the meme has.
    def featured_cursor(meme) = cursor_encryptor.encrypt_and_sign([ meme.id, meme.score ])

    def read_featured_cursor(cursor)
      cursor_encryptor.decrypt_and_verify(cursor)
    rescue ActiveSupport::MessageEncryptor::InvalidMessage
      nil
    end

    def cursor_encryptor
      key = Rails.application.key_generator.generate_key("featured cursor", ActiveSupport::MessageEncryptor.key_len)
      ActiveSupport::MessageEncryptor.new(key, url_safe: true, serializer: JSON)
    end

    def memes_json(memes)
      reactions = reactions_json(memes)
      comment_counts = Comment.visible_to(current_user).where(meme_id: memes.map(&:id)).group(:meme_id).count

      memes.map do |meme|
        meme.as_json(only: %i[ id caption created_at ]).merge(
          **reactions.fetch(meme.id),
          comment_count: comment_counts.fetch(meme.id, 0),
          author: user_json(meme.author),
          media: meme.media.map { |media| media_json(media) }
        )
      end
    end

    def media_json(media)
      media.as_json(only: %i[ id media_type width height alt_text ]).merge(url: url_for(media.file))
    end
end
