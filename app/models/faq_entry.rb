class FaqEntry < ApplicationRecord
  # "Do you vet these organizations?", linked from every page (bug bash 270102-007). If the entry is
  # ever deleted, the link still opens the FAQ.
  VETTING_ID = 20

  belongs_to :faq_category
  acts_as_list scope: :faq_category
end
