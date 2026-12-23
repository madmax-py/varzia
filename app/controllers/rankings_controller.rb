class RankingsController < ApplicationController
  # `period` is `week` (the default) or `month`. `me` is the user's own place,
  # even outside the list, or null when nobody laughed at their memes.
  def show
    period = params.fetch(:period, "week")
    return render json: { error: "invalid_period" }, status: :bad_request unless Ranking::PERIODS.include?(period)

    users = Ranking.new(period).users_for(current_user)
    me = users.find_by(id: current_user.id)

    render json: {
      users: users.with_attached_avatar.limit(Ranking::LIMIT).map { |user| user_json(user).merge(place_json(user)) },
      me: me && place_json(me)
    }
  end

  private
    def place_json(user) = { position: user.ranking_position, score: user.ranking_score }
end
