# A page section rewritten by an admin, in one language (bug bash 261019-004). Without a row the
# page shows its built-in text (app/views/about/texts).
class PageText < ApplicationRecord
  # Each section and the page it is on.
  PAGES = {
    "help_entering" => { controller: "/about", action: "help", anchor: "entering-facilities" },
    "guide_facilities" => { controller: "/about", action: "help", id: "facility" },
    "guide_conditions" => { controller: "/about", action: "help", id: "conditions" },
    "guide_search" => { controller: "/about", action: "help", id: "search" }
  }.freeze

  belongs_to :updated_by_user, class_name: "User", foreign_key: "updated_by_id", optional: true

  validates :key, inclusion: { in: PAGES.keys }, uniqueness: { scope: :locale }
  validates :locale, inclusion: { in: ->(_) { I18n.available_locales.map(&:to_s) } }
  validates :body, presence: true, length: { maximum: 100_000 }

  def self.body_for(key, locale = I18n.locale) = find_by(key:, locale: locale.to_s)&.body
end
