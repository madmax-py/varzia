# A conversation is a root comment and everything under it. `parent` is the
# comment being answered, at any depth, and `root` is where it all started.
class Comment < ApplicationRecord
  belongs_to :meme
  belongs_to :author, class_name: "User"
  # Optional: a comment without a parent is a root comment.
  belongs_to :parent, class_name: "Comment", optional: true

  belongs_to :root, class_name: "Comment", optional: true

  has_many :replies, class_name: "Comment", foreign_key: :parent_id, inverse_of: :parent

  # Browsers send line breaks as CRLF, which would count twice in the limit.
  normalizes :body, with: ->(body) { body.gsub("\r\n", "\n").strip }

  validates :body, presence: true, length: { maximum: 1_000 }
  validate :parent_on_same_meme

  before_validation -> { self.root = parent&.root || parent }, on: :create

  after_create :notify

  scope :visible, -> { where(deleted_at: nil) }
  scope :roots, -> { where(parent_id: nil) }
  scope :blocked_for, ->(user) {
    where(author_id: user.active_blocks.select(:blocked_id)).or(where(author_id: user.passive_blocks.select(:blocker_id)))
  }
  # Hides anyone on either side of a block, along with everything under them.
  scope :unblocked_for, ->(user) {
    under_blocked = unscoped.joins("INNER JOIN hidden ON comments.parent_id = hidden.id")
    hidden = unscoped.with_recursive(hidden: [ unscoped.blocked_for(user).select(:id), under_blocked.select(:id) ])
    where.not(id: hidden.from("hidden").select("hidden.id"))
  }
  scope :visible_to, ->(user) { visible.unblocked_for(user) }
  # Root comments, keeping the deleted ones that still hold a conversation.
  scope :threads_for, ->(user) {
    roots.unblocked_for(user)
      .and(unscoped.visible.or(unscoped.where(id: unscoped.visible_to(user).where.not(root_id: nil).select(:root_id))))
  }

  def deleted? = deleted_at.present?

  def soft_delete
    update(deleted_at: Time.current)
  end

  private
    # The meme's author hears once, even when the answer is to their comment.
    def notify
      answered = parent&.author
      Notification.notify(answered, :reply, actor: author, target: self) if answered
      Notification.notify(meme.author, :comment, actor: author, target: self) unless meme.author == answered
    end

    def parent_on_same_meme
      errors.add(:parent, "must belong to the same meme") if parent && parent.meme_id != meme_id
    end
end
