# Replies can now answer other replies, so `parent_id` is who was answered and
# `root_id` is the conversation. Until here every parent was a root.
class AddRootToComments < ActiveRecord::Migration[8.1]
  def up
    add_reference :comments, :root, type: :uuid, index: false, foreign_key: { to_table: :comments }
    execute "UPDATE comments SET root_id = parent_id"
    add_index :comments, [ :root_id, :created_at ]
    add_check_constraint :comments, "(parent_id IS NULL) = (root_id IS NULL)", name: "comments_root_check"
  end

  def down
    execute "UPDATE comments SET parent_id = root_id"
    remove_reference :comments, :root, foreign_key: { to_table: :comments }, index: false
  end
end
