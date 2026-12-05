class FaqCategory < ApplicationRecord
  has_many :faq_entries, -> { order("position") }
  acts_as_list
end
