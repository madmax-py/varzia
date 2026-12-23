class Meme < ApplicationRecord
  MAX_MEDIA = 10

  belongs_to :author, class_name: "User"
  # Optional: a meme without a community lives only on the author's profile.
  belongs_to :community, optional: true

  has_many :media, -> { order(:position) }, class_name: "MemeMedia", dependent: :destroy, inverse_of: :meme,
    autosave: true, index_errors: true
  has_many :meme_tags, dependent: :delete_all
  has_many :tags, through: :meme_tags
  has_many :laughs, dependent: :delete_all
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

  def deleted? = deleted_at.present?
  def removed? = removed_at.present?

  def soft_delete
    update(deleted_at: Time.current)
  end

  def remove_by_moderator
    update(removed_at: Time.current)
  end
end
