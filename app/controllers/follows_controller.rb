# Both actions are idempotent, so the client can retry safely.
class FollowsController < ApplicationController
  rate_limit to: 200, within: 1.hour, by: -> { current_user.id }, only: :create, with: -> { render json: { error: "too_many_requests" }, status: :too_many_requests }

  before_action :set_user

  def create
    return render json: { error: "cannot_follow_self" }, status: :unprocessable_content if @user == current_user

    current_user.active_follows.create_or_find_by!(followed: @user)
    render_follow(following: true)
  end

  def destroy
    current_user.active_follows.find_by(followed: @user)&.destroy
    render_follow(following: false)
  end

  private
    def set_user
      @user = User.visible_to(current_user).find_by!(username: params[:user_username])
    end

    def render_follow(following:)
      render json: { following:, followers_count: @user.followers.active.count }
    end
end
