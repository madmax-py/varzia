# Serves both /laugh and /skull; the route sets `reaction`. Both actions are
# idempotent, so the client can retry safely.
class ReactionsController < ApplicationController
  before_action :set_meme

  # Takes the place of the user's other reaction, if any.
  def create
    @meme.react(current_user, params[:reaction])
    render_reactions
  end

  def destroy
    @meme.unreact(current_user, params[:reaction])
    render_reactions
  end

  private
    def set_meme
      @meme = Meme.visible_to(current_user).find(params[:meme_id])
    end

    def render_reactions
      render json: reactions_json([ @meme.reload ]).fetch(@meme.id)
    end
end
