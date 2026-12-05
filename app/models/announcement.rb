# An email from the admins to a group of users (Admin › Announcements). Written in any language;
# the footer with the unsubscribe links is always English. AnnouncementSenderJob sends it a few
# at a time, within SiteSetting#email_daily_limit a day.
class Announcement < ApplicationRecord
  STATUSES = %w[draft scheduled sending sent canceled].freeze
  ROLES = %w[all admins editors].freeze
  SIGNED_IN_DAYS = [ 30, 90, 365 ].freeze
  # What the editor writes; anything else (scripts, styles, images) is removed when saving.
  TAGS = %w[p br div span strong b em i u s del a ul ol li h2 h3 h4 blockquote pre code hr table thead tbody tr th td].freeze

  # Raised when a send or schedule reaches an announcement that already started (a second click).
  class NotEditable < StandardError; end

  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :sent_by, class_name: "User", optional: true
  has_many :recipients, class_name: "AnnouncementRecipient", dependent: :delete_all

  before_validation { self.body_html = Announcement.clean_html(body_html) }
  before_validation { self.audience = Announcement.clean_audience(audience) }

  validates :subject, presence: true, length: { maximum: 200 }
  validates :status, inclusion: { in: STATUSES }
  validate { errors.add(:body_html, :blank) if body_text.blank? }

  scope :newest_first, -> { order(Arel.sql("COALESCE(started_at, updated_at) DESC")) }

  # Only TAGS and link addresses stay; scripts and styles go with their contents.
  def self.clean_html(html)
    doc = Nokogiri::HTML5.fragment(html.to_s)
    doc.css("script, style, template, iframe, object, embed, noscript").each(&:remove)
    Rails::HTML5::SafeListSanitizer.new.sanitize(doc.to_html, tags: TAGS, attributes: %w[href])
  end

  # role: all, admins or editors; signed_in_days: 30, 90 or 365 (blank for any); places: countries
  # ("HT") and states ("US|MS") of the facilities people manage; campaign_id: people managing a
  # facility in that campaign or network.
  def self.clean_audience(audience)
    audience = (audience.respond_to?(:to_unsafe_h) ? audience.to_unsafe_h : audience.to_h).stringify_keys
    days = audience["signed_in_days"].to_i
    places = Array(audience["places"]).map { |place| place.to_s.strip.upcase.first(80) }.grep(/\A[A-Z]{2,3}(\|.+)?\z/).uniq.first(100)
    campaign_id = audience["campaign_id"].to_i
    { "role" => ROLES.include?(audience["role"]) ? audience["role"] : "all",
      "signed_in_days" => SIGNED_IN_DAYS.include?(days) ? days : nil,
      "places" => places.presence,
      "campaign_id" => (campaign_id if campaign_id.positive?) }.compact
  end

  # Facilities a user manages (shelters_users), leaving out archived ones.
  MANAGED_FACILITIES_SQL = "SELECT 1 FROM shelters_users su JOIN shelters s ON s.id = su.shelter_id " \
                           "WHERE su.user_id = users.id AND s.archived_at IS NULL".freeze
  COUNTRY_SQL = "UPPER(TRIM(s.country))".freeze
  STATE_SQL = "UPPER(TRIM(s.state))".freeze

  def self.audience_users(audience)
    audience = clean_audience(audience)
    users = User.receiving_email(:announcements).where.not(email: [ nil, "" ])
    users = users.where(priv_admin: true) if audience["role"] == "admins"
    users = users.where(priv_write: true) if audience["role"] == "editors"
    users = users.where(logged_in_at: audience["signed_in_days"].days.ago..) if audience["signed_in_days"]
    users = users.where("EXISTS (#{MANAGED_FACILITIES_SQL} AND (#{places_sql(audience["places"])}))") if audience["places"]
    if audience["campaign_id"]
      users = users.where("EXISTS (#{MANAGED_FACILITIES_SQL} AND EXISTS (SELECT 1 FROM campaign_memberships cm " \
                          "WHERE cm.shelter_id = s.id AND cm.campaign_id = ?))", audience["campaign_id"])
    end
    users
  end

  def self.places_sql(places)
    conditions = places.map do |place|
      country, state = place.split("|", 2)
      state ? sanitize_sql_array([ "(#{COUNTRY_SQL} = ? AND #{STATE_SQL} = ?)", country, state ]) : sanitize_sql_array([ "#{COUNTRY_SQL} = ?", country ])
    end
    conditions.join(" OR ")
  end

  # The places people can be picked by, with how many could get an announcement: each country,
  # then its states, most people first. Someone with facilities in two states counts in both.
  def self.place_options
    receiving = User.receiving_email(:announcements).where.not(email: [ nil, "" ]).select(:id)
    base = "FROM shelters_users su JOIN shelters s ON s.id = su.shelter_id WHERE su.user_id IN (#{receiving.to_sql}) " \
           "AND s.archived_at IS NULL AND #{COUNTRY_SQL} <> ''"
    connection = ActiveRecord::Base.connection
    countries = connection.select_rows("SELECT #{COUNTRY_SQL}, COUNT(DISTINCT su.user_id) #{base} GROUP BY 1")
    states = connection.select_rows("SELECT #{COUNTRY_SQL}, #{STATE_SQL}, COUNT(DISTINCT su.user_id) #{base} AND #{STATE_SQL} <> '' GROUP BY 1, 2")
    countries.sort_by { |code, count| [ -count, Country.name_for(code).to_s ] }.flat_map do |code, count|
      [ { key: code, label: Country.name_for(code) || code, count: count, state: false } ] +
        states.select { |country, _, _| country == code }.sort_by { |_, state, n| [ -n, state ] }
              .map { |_, state, n| { key: "#{code}|#{state}", label: (code == "US" && Country::US_STATE_NAMES[state]) || state.titleize, count: n, state: true } }
    end
  end

  # Campaigns and networks with at least one person who could get an announcement.
  def self.campaign_options
    receiving = User.receiving_email(:announcements).where.not(email: [ nil, "" ]).select(:id)
    counts = ActiveRecord::Base.connection.select_rows(<<~SQL).to_h
      SELECT cm.campaign_id, COUNT(DISTINCT su.user_id) FROM campaign_memberships cm
      JOIN shelters s ON s.id = cm.shelter_id AND s.archived_at IS NULL
      JOIN shelters_users su ON su.shelter_id = s.id
      WHERE su.user_id IN (#{receiving.to_sql}) GROUP BY 1
    SQL
    Campaign.where(id: counts.keys).order(:name).map { |campaign| [ campaign, counts[campaign.id] ] }
  end

  # Readable names of the chosen places, for the summary.
  def self.place_labels(places)
    Array(places).map do |place|
      country, state = place.split("|", 2)
      name = Country.name_for(country) || country
      state ? "#{(country == "US" && Country::US_STATE_NAMES[state]) || state.titleize}, #{name}" : name
    end
  end

  def audience_users = Announcement.audience_users(audience)

  def editable? = status.in?(%w[draft scheduled])

  # Times are entered and shown in the site's time zone (STATS_TIME_ZONE, Eastern by default).
  def self.zone = VisitorLogIngest.zone

  # Sends it at a later time (AnnouncementSenderJob checks every minute). A second click with
  # the same time changes nothing; one after sending started raises NotEditable.
  def schedule!(at:, by:)
    with_lock do
      raise NotEditable unless editable?
      unless at.is_a?(Time) && at > 1.minute.from_now && at < 1.year.from_now
        errors.add(:scheduled_at, :invalid)
        raise ActiveRecord::RecordInvalid, self
      end
      update!(status: "scheduled", scheduled_at: at, sent_by: by)
    end
  end

  def unschedule!
    with_lock do
      raise NotEditable unless editable?
      update!(status: "draft", scheduled_at: nil)
    end
  end

  # The body as plain text, for the email's text part: blocks on their own lines, list items
  # with a dash and links followed by their address.
  def body_text
    doc = Nokogiri::HTML5.fragment(body_html.to_s)
    doc.css("a[href]").each { |link| link.add_next_sibling(" (#{link["href"]})") unless link.text.strip == link["href"] }
    doc.css("li").each { |item| item.prepend_child("- ") }
    doc.css("br").each { |br| br.replace("\n") }
    doc.css("td, th").each { |cell| cell.add_next_sibling(" ") }
    doc.css("p, div, h2, h3, h4, blockquote, pre, li, ul, ol, hr, tr").each { |block| block.add_next_sibling("\n\n") }
    doc.text.gsub(/[ \t]+\n/, "\n").gsub(/\n{3,}/, "\n\n").strip
  end

  # Lists the recipients and hands the announcement to the sender. Recipients are the audience
  # at this moment: anyone who turned announcements off in the meantime is left out.
  def start_sending!(by:)
    with_lock do
      raise NotEditable unless editable?
      now = Time.current
      rows = audience_users.pluck(:id, :email).map { |user_id, email| { announcement_id: id, user_id: user_id, email: email, status: "pending" } }
      AnnouncementRecipient.insert_all(rows, unique_by: %i[announcement_id user_id]) if rows.any?
      update!(status: rows.any? ? "sending" : "sent", started_at: now, finished_at: (now if rows.empty?), sent_by: by)
    end
  end

  # Stops a send: people not yet emailed are not emailed.
  def cancel!
    with_lock do
      return unless status.in?(%w[draft scheduled sending])
      recipients.pending.update_all(status: "canceled")
      update!(status: "canceled", finished_at: Time.current)
    end
  end

  def counts = recipients.group(:status).count

  def pending_count = recipients.pending.count
end
