# Both actions are idempotent, so the client can retry safely.
class LaughsController < ApplicationController
  before_action :set_meme

  def create
    @meme.laughs.create_or_find_by!(user: current_user)
    render_laughs(laughed: true)
  end

  def destroy
    @meme.laughs.find_by(user: current_user)&.destroy
    render_laughs(laughed: false)
  end

  private
    def set_meme
      @meme = Meme.visible_to(current_user).find(params[:meme_id])
    end

    def render_laughs(laughed:)
      render json: { laughed:, laugh_count: @meme.reload.laugh_count }
    end
end
