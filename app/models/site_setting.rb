# Site-wide settings edited by admins (one row). Until a row exists, the defaults
# below reproduce the values the templates used to hard-code.
class SiteSetting < ApplicationRecord
  # The About page is signed by the team now (bug bash 270102-005); drop these columns in a later release.
  self.ignored_columns += %w[about_contact_name about_contact_phone]

  CACHE_KEY = "site_settings/v2".freeze
  SEVERITIES = %w[info warning urgent].freeze
  EMAIL = URI::MailTo::EMAIL_REGEXP
  DEFAULTS = {
    site_name: "Disaster Relief Database",
    site_tagline: "Community coordination",
    site_tagline_es: "Coordinación comunitaria",
    site_tagline_fr: "Coordination communautaire",
    site_tagline_pt: "Coordenação comunitária",
    site_title: "Relief Database",
    # No personal names or numbers on the public Contact page (bug bash 261016-09).
    contact_general_name: "",
    contact_general_email: "info@reliefdatabase.org",
    contact_general_phone: "",
    contact_support_name: "",
    contact_support_email: "",
    donate_payee: "Agaric",
    donate_address: "Citizen Action Team\nPO Box 2525\nActon, MA 01720",
    donate_url: "",
    donate_email: "donations@citizenactionteam.org",
    quick_links: "Meals | Meals\nServices | Social Services\nHousing | Housing\nMedical | type:Medical Facility\n" \
                 "Clothing | Clothing\nVolunteers | Volunteer",
    banner_enabled: false,
    mcp_enabled: true,
    banner_severity: "info",
    theme: SiteTheme::DEFAULT,
    email_theme: SiteTheme::DEFAULT
  }.freeze

  validates :site_name, :site_title, presence: true, length: { maximum: 60 }
  validates :site_tagline, :site_tagline_es, :site_tagline_fr, :site_tagline_pt, length: { maximum: 80 }
  validates :contact_general_name, :contact_support_name, :donate_payee, length: { maximum: 120 }
  validates :contact_general_phone, length: { maximum: 40 }
  validates :donate_address, length: { maximum: 500 }
  validates :contact_general_email, :contact_support_email, :donate_email,
            format: { with: EMAIL, message: :not_email }, allow_blank: true
  validates :donate_url, :banner_link_url, length: { maximum: 500 }
  validates :banner_message, length: { maximum: 280 }
  validates :banner_link_text, length: { maximum: 60 }
  validates :banner_severity, inclusion: { in: SEVERITIES }
  validates :theme, :email_theme, inclusion: { in: ->(_) { SiteTheme.keys } }
  validates :banner_message, presence: { message: :required_for_banner }, if: :banner_enabled?
  validate :web_urls
  validate :quick_links_format
  validate :staff_ips_format
  validate :banner_window

  validates :email_daily_limit, numericality: { only_integer: true, in: 0..1000 }

  after_commit { ProcessCache.delete(CACHE_KEY); Rails.cache.delete(CACHE_KEY) }

  # The settings in effect: the saved row, or the defaults when none exists yet.
  def self.current
    attributes = ProcessCache.fetch(CACHE_KEY) { Rails.cache.fetch(CACHE_KEY) { first&.attributes&.except("id", "created_at") || {} } }
    # Only known columns: a cached row from newer or older code must not break page loads.
    new(DEFAULTS.merge(attributes.slice(*column_names).symbolize_keys.compact)).tap(&:readonly!)
  rescue ActiveRecord::StatementInvalid
    new(DEFAULTS).tap(&:readonly!)
  end

  # The row admins edit (built from the defaults the first time).
  def self.instance
    first || new(DEFAULTS)
  end

  # The header brand line in the interface language, falling back to the English one.
  def localized_tagline
    { es: site_tagline_es, fr: site_tagline_fr, "pt-BR": site_tagline_pt }[I18n.locale].presence || site_tagline
  end

  # [[label, search term], ...] for the header "Find support" links.
  def quick_link_pairs
    quick_links.to_s.lines.map(&:strip).reject(&:blank?).filter_map do |line|
      label, term = line.split("|", 2).map { |part| part.to_s.strip }
      [ label, term ] if label.present? && term.present?
    end
  end

  def donate_address_lines
    donate_address.to_s.lines.map(&:strip).reject(&:blank?)
  end

  def banner_active?(now = Time.current)
    banner_enabled? && banner_message.present? &&
      (banner_starts_at.nil? || banner_starts_at <= now) && (banner_ends_at.nil? || banner_ends_at > now)
  end

  # Changes whenever the announcement changes, so a new message reappears for
  # visitors who dismissed an earlier one.
  def banner_version
    Digest::SHA256.hexdigest([ banner_message, banner_link_url, banner_link_text, banner_starts_at ].join("\u0000"))[0, 12]
  end

  # Addresses (or ranges like 203.0.113.0/24) whose visits count as staff in Admin › Visitor stats.
  def staff_ip_ranges
    staff_ips.to_s.split(/[\s,]+/).reject(&:blank?).filter_map { |value| IPAddr.new(value) rescue nil }
  end

  private

  def web_urls
    %i[donate_url banner_link_url].each do |field|
      value = public_send(field)
      next if value.blank?
      uri = begin
        URI.parse(value)
      rescue URI::InvalidURIError
        nil
      end
      errors.add(field, :not_web_address) unless uri.is_a?(URI::HTTP) && uri.host.present?
    end
  end

  def quick_links_format
    lines = quick_links.to_s.lines.map(&:strip).reject(&:blank?)
    errors.add(:quick_links, :too_many_links) if lines.size > 12
    bad = lines.reject { |line| line.count("|") == 1 && line.split("|").map(&:strip).all?(&:present?) }
    errors.add(:quick_links, :bad_line, line: bad.first.truncate(40)) if bad.any?
    if lines.any? { |line| line.split("|").first.to_s.strip.length > 40 || line.split("|").last.to_s.strip.length > 100 }
      errors.add(:quick_links, :too_long_parts)
    end
  end

  def staff_ips_format
    values = staff_ips.to_s.split(/[\s,]+/).reject(&:blank?)
    errors.add(:staff_ips, :too_many) if values.size > 50
    bad = values.find { |value| (IPAddr.new(value) rescue nil).nil? }
    errors.add(:staff_ips, :bad_address, value: bad.truncate(40)) if bad
  end

  def banner_window
    return unless banner_starts_at && banner_ends_at && banner_ends_at <= banner_starts_at
    errors.add(:banner_ends_at, :after_start)
  end
end
