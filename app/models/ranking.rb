# Who made people laugh the most this week or this month. It counts laughs by
# when they were given, so an old meme still scores. Read straight from the
# laughs; RankingEntry can store the result once this gets too slow.
class Ranking
  PERIODS = %w[ week month ].freeze
  LIMIT = 10
  TIME_ZONE = ActiveSupport::TimeZone["America/Sao_Paulo"]

  def initialize(period)
    raise ArgumentError, "unknown period: #{period}" unless PERIODS.include?(period)
    @period = period
  end

  # Weeks start on Monday.
  def starts_at
    now = TIME_ZONE.now
    @period == "week" ? now.beginning_of_week(:monday) : now.beginning_of_month
  end

  # Users with a `ranking_position` and a `ranking_score`. Positions are the same
  # for everyone: hiding someone from `viewer` leaves a gap.
  def users_for(viewer)
    User.visible_to(viewer)
      .joins("INNER JOIN (#{scores.to_sql}) scores ON scores.author_id = users.id")
      .select("users.*, scores.ranking_position, scores.ranking_score")
      .order("scores.ranking_position", :username)
  end

  private
    # Ties share a position. Laughing at your own meme doesn't count, nor do
    # laughs from inactive accounts or in private communities.
    def scores
      memes = Meme.visible.where(author_id: User.active.select(:id))
      memes = memes.where(community_id: nil).or(memes.where(community_id: Community.where(is_private: false).select(:id)))

      Laugh.joins(:meme)
        .where(created_at: starts_at.., meme_id: memes.select(:id), user_id: User.active.select(:id))
        .where("laughs.user_id <> memes.author_id")
        .group("memes.author_id")
        .select("memes.author_id, COUNT(*) AS ranking_score, RANK() OVER (ORDER BY COUNT(*) DESC) AS ranking_position")
    end
end
