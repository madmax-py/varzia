class User < ApplicationRecord
  # Real file types (read from the content, not the name). No GIF: it would
  # move next to every meme.
  AVATAR_TYPES = %i[ jpeg png webp ].freeze
  MAX_AVATAR_SIZE = 5.megabytes
  SUGGESTION_WINDOW = 30.days

  # The column is password_hash; has_secure_password expects password_digest.
  alias_attribute :password_digest, :password_hash
  has_secure_password

  enum :status, { active: "active", suspended: "suspended", banned: "banned" }, default: :active, validate: true

  has_one_attached :avatar

  has_many :memes, foreign_key: :author_id, inverse_of: :author
  has_many :comments, foreign_key: :author_id, inverse_of: :author
  has_many :laughs, dependent: :delete_all
  has_many :skulls, dependent: :delete_all
  has_many :laughed_memes, through: :laughs, source: :meme

  has_many :active_follows, class_name: "Follow", foreign_key: :follower_id, inverse_of: :follower, dependent: :delete_all
  has_many :passive_follows, class_name: "Follow", foreign_key: :followed_id, inverse_of: :followed, dependent: :delete_all
  has_many :following, through: :active_follows, source: :followed
  has_many :followers, through: :passive_follows, source: :follower

  has_many :active_blocks, class_name: "Block", foreign_key: :blocker_id, inverse_of: :blocker, dependent: :delete_all
  has_many :passive_blocks, class_name: "Block", foreign_key: :blocked_id, inverse_of: :blocked, dependent: :delete_all
  has_many :blocked_users, through: :active_blocks, source: :blocked

  has_many :owned_communities, class_name: "Community", foreign_key: :owner_id, inverse_of: :owner
  has_many :community_memberships, class_name: "CommunityMember", dependent: :delete_all
  has_many :communities, through: :community_memberships

  has_many :sessions, dependent: :delete_all
  has_many :subscriptions
  has_many :notifications, dependent: :delete_all
  has_many :reports, foreign_key: :reporter_id, inverse_of: :reporter

  validates :username, presence: true, uniqueness: true, format: { with: /\A[a-zA-Z0-9_]{3,30}\z/ }
  validates :email, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  # Nil is covered by has_secure_password, and skipped when the password isn't changing.
  validates :password, length: { minimum: 8 }, allow_nil: true
  validates :display_name, length: { maximum: 50 }
  validates :bio, length: { maximum: 300 }
  validate :avatar_acceptable

  normalizes :display_name, with: ->(name) { name.strip.presence }
  # Browsers send line breaks as CRLF, which would count twice in the limit.
  normalizes :bio, with: ->(bio) { bio.gsub("\r\n", "\n").strip.presence }
  normalizes :email, with: ->(email) { email.strip.downcase }
  normalizes :username, with: ->(username) { username.strip.delete_prefix("@") }

  # Hides inactive accounts and anyone on either side of a block.
  scope :visible_to, ->(user) {
    active
      .where.not(id: user.active_blocks.select(:blocked_id))
      .where.not(id: user.passive_blocks.select(:blocker_id))
  }
  # Usernames that start with the query come first.
  scope :search, ->(query) {
    term = sanitize_sql_like(query)
    where("username ILIKE :term OR display_name ILIKE :term", term: "%#{term}%")
      .order([ Arel.sql("username ILIKE ? DESC"), "#{term}%" ], :username)
  }
  # Who made people laugh the most lately, among those `user` doesn't follow.
  scope :suggested_to, ->(user) {
    recent_memes = Meme.visible_to(user).where(created_at: SUGGESTION_WINDOW.ago..)
    where.not(id: user.active_follows.select(:followed_id))
      .joins(:memes).where(memes: { id: recent_memes.select(:id) })
      .group(:id).order(Arel.sql("SUM(memes.laugh_count) DESC"), :username)
  }

  # Only public fields by default; pass `only:` to expose more (e.g. email to the owner).
  def as_json(options = nil)
    super({ only: %i[ id username display_name bio created_at ] }.merge(options || {}))
  end

  # Takes a multipart upload. Anything else (such as a string) is refused.
  def avatar_upload=(upload)
    @avatar_invalid = !upload.is_a?(ActionDispatch::Http::UploadedFile) || AVATAR_TYPES.exclude?(FastImage.type(upload.tempfile))
    return if @avatar_invalid

    upload.rewind
    self.avatar = upload
  end

  def blocking?(user)
    active_blocks.exists?(blocked_id: user.id)
  end

  def following?(user)
    active_follows.exists?(followed_id: user.id)
  end

  private
    def avatar_acceptable
      if @avatar_invalid
        errors.add(:avatar, "must be a JPEG, PNG or WebP")
      elsif avatar.attached? && avatar.byte_size > MAX_AVATAR_SIZE
        errors.add(:avatar, "must be at most #{MAX_AVATAR_SIZE / 1.megabyte} MB")
      end
    end
end
