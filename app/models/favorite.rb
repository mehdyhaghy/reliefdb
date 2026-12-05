# A facility or network a signed-in user starred, listed under My favorites (bug bash 261019-005).
class Favorite < ApplicationRecord
  belongs_to :user
  belongs_to :favoritable, polymorphic: true

  validates :favoritable_type, inclusion: { in: %w[Shelter Campaign] }
  validates :favoritable_id, uniqueness: { scope: %i[user_id favoritable_type] }
end
