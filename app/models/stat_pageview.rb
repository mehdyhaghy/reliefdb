# One page load (or PDF download) counted for Admin › Visitor stats.
class StatPageview < ApplicationRecord
  belongs_to :visit, class_name: "StatVisit", foreign_key: :stat_visit_id
end
