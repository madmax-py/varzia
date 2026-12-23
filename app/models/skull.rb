# The opposite of a laugh: the meme died. One per user per meme, never along
# with a laugh.
class Skull < ApplicationRecord
  belongs_to :user
  belongs_to :meme, counter_cache: :skull_count
end
