# Active Storage ships a direct upload endpoint that doesn't ask for login, so
# anyone could store files. Uploads go through POST /memes instead.
Rails.application.config.to_prepare do
  ActiveStorage::DirectUploadsController.before_action { head :not_found }
end
