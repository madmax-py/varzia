class ApplicationController < ActionController::API
  include Authentication

  rescue_from ActiveRecord::RecordNotFound do
    render json: { error: "not_found" }, status: :not_found
  end

  private
    # What anyone can see.
    def user_json(user)
      user.as_json.merge(avatar_url: (url_for(user.avatar) if user.avatar.attached?))
    end

    # The owner also sees private fields.
    def me_json(user)
      user_json(user).merge(user.as_json(only: %i[ email status ]))
    end

    # By meme id. Only the author gets to know how many skulls a meme has.
    def reactions_json(memes)
      laughed_ids = current_user.laughs.where(meme_id: memes.map(&:id)).pluck(:meme_id).to_set
      skulled_ids = current_user.skulls.where(meme_id: memes.map(&:id)).pluck(:meme_id).to_set

      memes.to_h do |meme|
        json = { laughed: laughed_ids.include?(meme.id), laugh_count: meme.laugh_count, skulled: skulled_ids.include?(meme.id) }
        json[:skull_count] = meme.skull_count if meme.author_id == current_user.id
        [ meme.id, json ]
      end
    end
end
