# One laugh per user per meme. Rankings are computed from this table.
class Laugh < ApplicationRecord
  belongs_to :user
  belongs_to :meme, counter_cache: :laugh_count

  after_create -> { Notification.notify(meme.author, :laugh, actor: user, target: meme) }
  after_destroy -> { Notification.laugh.where(user_id: meme.author_id, actor: user, target: meme).delete_all }
end
