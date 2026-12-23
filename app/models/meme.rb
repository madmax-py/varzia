class Meme < ApplicationRecord
  MAX_MEDIA = 10
  FEATURED_WINDOW = 7.days
  REACTIONS = %w[ laughs skulls ].freeze
  # Skulls only weigh here; the laugh count itself never drops because of them.
  SCORE = Arel.sql("(memes.laugh_count - memes.skull_count)")

  belongs_to :author, class_name: "User"
  # Optional: a meme without a community lives only on the author's profile.
  belongs_to :community, optional: true

  has_many :media, -> { order(:position) }, class_name: "MemeMedia", dependent: :destroy, inverse_of: :meme,
    autosave: true, index_errors: true
  has_many :meme_tags, dependent: :delete_all
  has_many :tags, through: :meme_tags
  has_many :laughs, dependent: :delete_all
  has_many :skulls, dependent: :delete_all
  has_many :comments

  # Browsers send line breaks as CRLF, which would count twice in the limit.
  normalizes :caption, with: ->(caption) { caption.gsub("\r\n", "\n") }

  validates :caption, length: { maximum: 2_000 }
  validates :caption, presence: { message: "can't be blank without media" }, if: -> { media.empty? }
  validates :media, length: { maximum: MAX_MEDIA, message: "can have at most #{MAX_MEDIA} files" }

  scope :visible, -> { where(deleted_at: nil, removed_at: nil) }
  # Hides memes from private communities the user isn't in, and from anyone on
  # either side of a block.
  scope :visible_to, ->(user) {
    visible
      .where.not(author_id: user.active_blocks.select(:blocked_id))
      .where.not(author_id: user.passive_blocks.select(:blocker_id))
      .and(unscoped.where(community_id: nil).or(unscoped.where(community_id: Community.visible_to(user).select(:id))))
  }
  scope :recent, -> { order(created_at: :desc, id: :desc) }
  # Keyset pagination over `recent`: stays stable while new memes come in.
  scope :older_than, ->(meme) { where("(memes.created_at, memes.id) < (?, ?)", meme.created_at, meme.id) }
  # The latest memes with more laughs than skulls, by the difference.
  scope :featured, -> {
    where(created_at: FEATURED_WINDOW.ago..).where("#{SCORE} > 0").order(SCORE.desc, created_at: :desc, id: :desc)
  }
  # Keyset pagination over `featured`. Takes the score `meme` had when it was
  # listed, since it may have changed by the time the next page is asked for.
  scope :ranked_below, ->(meme, score) {
    where("(#{SCORE}, memes.created_at, memes.id) < (?, ?, ?)", score, meme.created_at, meme.id)
  }

  def deleted? = deleted_at.present?
  def removed? = removed_at.present?

  def score = laugh_count - skull_count

  # The lock keeps two quick taps from leaving both reactions.
  def react(user, reaction)
    with_lock do
      (REACTIONS - [ reaction ]).each { |other| public_send(other).where(user:).destroy_all }
      reactions(reaction).find_or_create_by!(user:)
    end
  end

  def unreact(user, reaction)
    with_lock { reactions(reaction).where(user:).destroy_all }
  end

  def soft_delete
    update(deleted_at: Time.current)
  end

  def remove_by_moderator
    update(removed_at: Time.current)
  end

  private
    def reactions(name)
      raise ArgumentError, "unknown reaction: #{name}" unless REACTIONS.include?(name)
      public_send(name)
    end
end
