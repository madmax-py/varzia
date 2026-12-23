# The file now lives in Active Storage (MemeMedia#file).
class RemoveMediaUrlFromMemeMedia < ActiveRecord::Migration[8.1]
  def change
    remove_column :meme_media, :media_url, :string, null: false
  end
end
