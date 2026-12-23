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
end
