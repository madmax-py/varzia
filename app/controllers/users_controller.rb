class UsersController < ApplicationController
  LIMIT = 30

  # With `q`, searches by username or name. Without it, suggests people the
  # user doesn't follow yet.
  def index
    query = params[:q].to_s.strip.delete_prefix("@")
    users = User.visible_to(current_user).where.not(id: current_user.id)
    users = query.present? ? users.search(query) : users.suggested_to(current_user)
    users = users.with_attached_avatar.limit(LIMIT).to_a
    followed_ids = current_user.active_follows.where(followed_id: users.map(&:id)).pluck(:followed_id).to_set

    render json: { users: users.map { |user| user_json(user).merge(following: followed_ids.include?(user.id)) } }
  end

  def show
    user = User.visible_to(current_user).find_by!(username: params[:username])
    memes = Meme.visible_to(current_user).where(author: user)

    render json: {
      user: user_json(user).merge(
        following: current_user.following?(user),
        followers_count: user.followers.active.count,
        following_count: user.following.active.count,
        memes_count: memes.count,
        laughs_count: memes.sum(:laugh_count)
      )
    }
  end
end
