# An organization a visitor suggests from the Contact page, or feedback sent from it, waiting
# for an admin to look at it in Admin › Suggestions.
class OrgSuggestion < ApplicationRecord
  STATUSES = %w[new done].freeze
  KINDS = %w[organization feedback].freeze
  MAX_LINKS = 3

  normalizes :name, :place, :website, :contact, with: ->(value) { value.to_s.squish.presence }
  normalizes :details, with: ->(value) { value.to_s.strip.presence }

  validates :kind, inclusion: { in: KINDS }
  validates :name, presence: true, if: :organization?
  validates :details, presence: true, if: :feedback?
  validates :name, length: { maximum: 200 }
  validates :place, :contact, length: { maximum: 200 }
  validates :website, length: { maximum: 300 }
  validates :details, length: { maximum: 2000 }
  validates :status, inclusion: { in: STATUSES }
  # Link-stuffed messages are spam, not suggestions.
  validate { errors.add(:details, :too_many_links) if details.to_s.scan(%r{https?://}i).size > MAX_LINKS }

  scope :pending, -> { where(status: "new") }
  scope :organizations, -> { where(kind: "organization") }
  scope :newest_first, -> { order(created_at: :desc) }

  def organization? = kind == "organization"
  def feedback? = kind == "feedback"
end
