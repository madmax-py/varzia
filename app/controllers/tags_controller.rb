class TagsController < ApplicationController
  LIMIT = 10

  # With `q`, tags that start with it. Without it, the ones in use this week.
  # `memes_count` covers the same memes: all of them, or only this week's.
  def index
    memes = Meme.visible_to(current_user)
    query = Tag.slug_for(params[:q])
    tags = if query.present?
      Tag.used_in(memes).starting_with(query)
    else
      Tag.used_in(memes.where(created_at: Tag::TRENDING_WINDOW.ago..))
    end

    render json: { tags: tags.limit(LIMIT).map { |tag| listed_tag_json(tag) } }
  end

  # Not found when the user can't see any meme with it.
  def show
    tag = Tag.used_in(Meme.visible_to(current_user)).find_by!(slug: Tag.slug_for(params[:slug]))
    render json: { tag: listed_tag_json(tag) }
  end

  private
    def listed_tag_json(tag) = tag_json(tag).merge(memes_count: tag.memes_count)
end
