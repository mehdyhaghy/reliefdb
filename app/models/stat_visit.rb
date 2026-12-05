# A visit for Admin › Visitor stats: page views by one browser with no gap of more than
# VisitorLogIngest::VISIT_GAP. Filled from Pingap's access log by VisitorLogIngest.
class StatVisit < ApplicationRecord
  has_many :page_views, class_name: "StatPageview", dependent: :delete_all
end
