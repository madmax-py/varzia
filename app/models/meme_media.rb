class MemeMedia < ApplicationRecord
  self.table_name = "meme_media"

  # Real file type (read from the content, not the name) => media type.
  # Video is in the schema but uploads don't accept it yet.
  UPLOAD_TYPES = { jpeg: "image", png: "image", webp: "image", gif: "gif" }.freeze
  MAX_FILE_SIZE = 15.megabytes

  belongs_to :meme

  has_one_attached :file

  # Nil is reported by the file validations, with a clearer message.
  enum :media_type, { image: "image", gif: "gif", video: "video" }, validate: { allow_nil: true }

  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, uniqueness: { scope: :meme_id }
  validates :width, :height, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :alt_text, length: { maximum: 1_000 }
  validate :file_acceptable

  # Takes a multipart upload and fills in the type and dimensions. Anything
  # else (such as a string) is ignored and fails validation as a missing file.
  def upload=(upload)
    return unless upload.is_a?(ActionDispatch::Http::UploadedFile)

    image = FastImage.new(upload.tempfile)
    self.media_type = UPLOAD_TYPES[image.type]
    self.width, self.height = image.size if media_type
    upload.rewind
    self.file = upload
  end

  private
    def file_acceptable
      if !file.attached?
        errors.add(:file, :blank)
      elsif media_type.nil?
        errors.add(:file, "must be a JPEG, PNG, WebP or GIF")
      elsif file.byte_size > MAX_FILE_SIZE
        errors.add(:file, "must be at most #{MAX_FILE_SIZE / 1.megabyte} MB")
      end
    end
end
