# Conversations have two levels: root comments and their replies.
class Comment < ApplicationRecord
  belongs_to :meme
  belongs_to :author, class_name: "User"
  # Optional: a comment without a parent is a root comment.
  belongs_to :parent, class_name: "Comment", optional: true

  has_many :replies, class_name: "Comment", foreign_key: :parent_id, inverse_of: :parent

  # The comment being answered. It may be a reply, while the parent is always
  # the root of the conversation.
  attr_accessor :replied_to

  # Browsers send line breaks as CRLF, which would count twice in the limit.
  normalizes :body, with: ->(body) { body.gsub("\r\n", "\n").strip }

  validates :body, presence: true, length: { maximum: 1_000 }
  validate :parent_on_same_meme, :parent_is_root

  after_create :notify

  scope :visible, -> { where(deleted_at: nil) }
  scope :roots, -> { where(parent_id: nil) }
  scope :blocked_for, ->(user) {
    where(author_id: user.active_blocks.select(:blocked_id)).or(where(author_id: user.passive_blocks.select(:blocker_id)))
  }
  # Hides anyone on either side of a block, along with the replies they got.
  scope :unblocked_for, ->(user) {
    blocked = unscoped.blocked_for(user).select(:id)
    where.not(id: blocked).and(unscoped.where(parent_id: nil).or(unscoped.where.not(parent_id: blocked)))
  }
  scope :visible_to, ->(user) { visible.unblocked_for(user) }
  # Root comments, keeping the deleted ones that still hold a conversation.
  scope :threads_for, ->(user) {
    roots.unblocked_for(user)
      .and(unscoped.visible.or(unscoped.where(id: unscoped.visible_to(user).where.not(parent_id: nil).select(:parent_id))))
  }

  def deleted? = deleted_at.present?

  def soft_delete
    update(deleted_at: Time.current)
  end

  private
    # The meme's author hears once, even when the answer is to their comment.
    def notify
      answered = (replied_to || parent)&.author
      Notification.notify(answered, :reply, actor: author, target: self) if answered
      Notification.notify(meme.author, :comment, actor: author, target: self) unless meme.author == answered
    end

    def parent_on_same_meme
      errors.add(:parent, "must belong to the same meme") if parent && parent.meme_id != meme_id
    end

    def parent_is_root
      errors.add(:parent, "must be a root comment") if parent&.parent_id
    end
end
