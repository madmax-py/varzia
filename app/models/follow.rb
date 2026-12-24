class Follow < ApplicationRecord
  belongs_to :follower, class_name: "User"
  belongs_to :followed, class_name: "User"

  validate :not_self

  after_create -> { Notification.notify(followed, :follow, actor: follower) }
  after_destroy -> { Notification.follow.where(user: followed, actor: follower).delete_all }

  private
    def not_self
      errors.add(:followed, "can't be yourself") if follower_id == followed_id
    end
end
