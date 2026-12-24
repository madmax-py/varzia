# One row per laugh, comment, reply or follow. The target is the meme for a
# laugh, the comment for a comment or reply, and nothing for a follow. Skulls
# never notify.
class Notification < ApplicationRecord
  WINDOW = 30.days

  # `type` holds the notification kind, not a subclass name.
  self.inheritance_column = nil

  belongs_to :user
  belongs_to :actor, class_name: "User"
  belongs_to :target, polymorphic: true, optional: true

  enum :type, { laugh: "laugh", comment: "comment", reply: "reply", follow: "follow" }, validate: true

  scope :unread, -> { where(read_at: nil) }
  # Lately, leaving out whatever `user` can no longer see: deleted memes and
  # comments, inactive accounts and anyone on either side of a block.
  scope :visible_to, ->(user) {
    memes = Meme.visible_to(user)
    comments = Comment.visible_to(user).where(meme_id: memes.select(:id))
    where(created_at: WINDOW.ago.., actor_id: User.visible_to(user).select(:id))
      .and(unscoped.follow
        .or(unscoped.laugh.where(target_id: memes.select(:id)))
        .or(unscoped.where(type: %w[ comment reply ], target_id: comments.select(:id))))
  }

  # Joins the laughs at the same meme: "Fulano and 40 others". Each record
  # stands for its group, with the latest actor and date, how many there are
  # in `total`, and whether any is `unread`. Its id is the meme's for laughs.
  def self.grouped
    groups = select(<<~SQL).group("group_id, type, target_type, target_id")
      CASE WHEN type = 'laugh' THEN target_id ELSE id END AS group_id, type, target_type, target_id,
      (ARRAY_AGG(actor_id ORDER BY created_at DESC))[1] AS actor_id,
      MAX(created_at) AS latest_at, COUNT(*) AS total, BOOL_OR(read_at IS NULL) AS unread
    SQL
    unscoped.from(groups, :groups)
  end

  # Nobody hears about what they did themselves.
  def self.notify(user, type, actor:, target: nil)
    create!(user:, type:, actor:, target:) unless user == actor
  end
end
