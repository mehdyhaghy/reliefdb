# The day's visitor key (VisitorLogIngest.visitor_key) of a browser a signed-in admin or editor
# used. Visitor stats marks visits with these keys as staff. Kept a few days only.
class StatStaffKey < ApplicationRecord
  RETENTION = 3.days

  def self.remember(key)
    insert_all([ { visitor_key: key, created_at: Time.current } ], unique_by: :visitor_key)
  end
end
