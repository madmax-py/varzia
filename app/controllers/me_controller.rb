class MeController < ApplicationController
  rate_limit to: 30, within: 1.hour, by: -> { current_user.id }, only: :update, with: -> { render json: { error: "too_many_requests" }, status: :too_many_requests }

  def show
    render json: { user: me_json(current_user) }
  end

  # Multipart when there is a picture: `user[avatar]`. To go back to having
  # none, send `user[remove_avatar]`.
  def update
    attributes = params.expect(user: [ :display_name, :bio, :avatar, :remove_avatar ])
    current_user.assign_attributes(attributes.slice(:display_name, :bio))
    if attributes.key?(:avatar)
      current_user.avatar_upload = attributes[:avatar]
    elsif ActiveModel::Type::Boolean.new.cast(attributes[:remove_avatar])
      current_user.avatar = nil
    end

    if current_user.save
      render json: { user: me_json(current_user) }
    else
      render json: { errors: current_user.errors }, status: :unprocessable_content
    end
  end
end
