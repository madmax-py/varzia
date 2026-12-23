# The ranking reads every laugh given since the start of the week or month.
class IndexLaughsOnCreatedAt < ActiveRecord::Migration[8.1]
  def change
    add_index :laughs, :created_at
  end
end
