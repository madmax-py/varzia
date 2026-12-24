class AddReplyToNotificationTypes < ActiveRecord::Migration[8.1]
  def change
    remove_check_constraint :notifications, "type IN ('laugh', 'comment', 'follow')", name: "notifications_type_check"
    add_check_constraint :notifications, "type IN ('laugh', 'comment', 'reply', 'follow')", name: "notifications_type_check"
  end
end
