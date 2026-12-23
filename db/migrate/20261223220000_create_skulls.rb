class CreateSkulls < ActiveRecord::Migration[8.1]
  def change
    create_table :skulls, primary_key: [ :user_id, :meme_id ] do |t|
      t.references :user, type: :uuid, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :meme, type: :uuid, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.datetime :created_at, null: false

      t.index [ :meme_id, :created_at ]
    end

    add_column :memes, :skull_count, :integer, null: false, default: 0
    add_check_constraint :memes, "skull_count >= 0", name: "memes_skull_count_check"
  end
end
