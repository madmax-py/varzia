# The opposite of a laugh: the meme died. One per user per meme, never along
# with a laugh. Only the meme's author may know how many there are.
class Skull < ApplicationRecord
  belongs_to :user
  belongs_to :meme, counter_cache: :skull_count
end
