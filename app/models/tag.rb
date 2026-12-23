# What a meme is about. The slug has no accents, so "Várzea" and "varzea" are the
# same tag; the name keeps the spelling of whoever used it first.
class Tag < ApplicationRecord
  SLUG_FORMAT = /\A[a-z0-9_]{2,30}\z/
  TRENDING_WINDOW = 7.days

  has_many :meme_tags, dependent: :delete_all
  has_many :memes, through: :meme_tags

  # Uniqueness is left to the index, so two people can post a new tag at once.
  validates :slug, format: { with: SLUG_FORMAT }
  validates :name, presence: true

  # With `memes_count`, how many of `memes` have the tag. The ones used by more
  # people come first, so nobody gets a tag to the top alone.
  scope :used_in, ->(memes) {
    joins(:memes).where(memes: { id: memes.select(:id) })
      .group(:id).select("tags.*, COUNT(*) AS memes_count")
      .order(Arel.sql("COUNT(DISTINCT memes.author_id) DESC, COUNT(*) DESC"), :slug)
  }
  scope :starting_with, ->(slug) { where("tags.slug LIKE ?", "#{sanitize_sql_like(slug)}%") }

  def self.name_for(text) = text.to_s.unicode_normalize(:nfc).strip.delete_prefix("#").downcase
  def self.slug_for(text) = I18n.transliterate(name_for(text)).downcase

  def self.named(text)
    find_or_create_by!(slug: slug_for(text)) { |tag| tag.name = name_for(text) }
  end
end
