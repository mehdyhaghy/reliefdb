# A disaster response or cause that facilities can join (for example "2010 Haiti
# Earthquake"), or a network of organizations (co-ops, mutual aid). Replaces the legacy
# "Support for Named Disaster: …" and "Affiliation: …" pseudo-items.
class Campaign < ApplicationRecord
  # Store real UTF-8 characters: decode HTML character codes and repair legacy encoding damage.
  normalizes(*TextEncodingRepair.columns_for("Campaign"), with: ->(value) { TextEncodingRepair.repair(value) })
  STATUSES = { "active" => "Active", "ongoing" => "Ongoing", "archived" => "Archived" }.freeze

  has_many :memberships, class_name: "CampaignMembership", dependent: :destroy
  has_many :facilities, through: :memberships, source: :shelter
  has_many :favorites, as: :favoritable, dependent: :delete_all
  belongs_to :updated_by_user, class_name: "User", foreign_key: "updated_by_id", optional: true

  validates :name, presence: true, length: { maximum: 200 }
  validates :slug, presence: true, uniqueness: true, format: { with: /\A[a-z0-9-]+\z/ }
  validates :status, inclusion: { in: STATUSES.keys }
  validates :description, length: { maximum: 5000 }
  validate { errors.add(:ended_on, :after_start) if started_on && ended_on && ended_on < started_on }

  before_validation { self.slug = Campaign.unique_slug(name, id) if slug.blank? && name.present? }
  # Networks are always on-going (bug bash 261018-004).
  before_validation { self.status = "ongoing" if network? }

  scope :current, -> { where(status: %w[active ongoing]) }
  scope :archived, -> { where(status: "archived") }
  scope :networks, -> { where(network: true) }
  # What a facility can join: current campaigns, and any network, past ones included.
  scope :joinable, -> { where(status: %w[active ongoing]).or(where(network: true)) }
  scope :causes, -> { where(network: false) }
  # Editors-only campaigns (communities that could be targeted) are hidden from everyone else.
  scope :visible_to, ->(user) { Item.coordinator?(user) ? all : where(editors_only: false) }
  # Newest start date first; campaigns without a start date last.
  scope :newest_first, -> { order(Arel.sql("campaigns.started_on DESC NULLS LAST, campaigns.created_at DESC, campaigns.name")) }
  # Newest first by when the first facility joined; campaigns without facilities by start date, undated ones last.
  scope :by_first_joined, lambda {
    left_joins(:memberships).group(:id)
      .order(Arel.sql("COALESCE(MIN(campaign_memberships.joined_at), campaigns.started_on) DESC NULLS LAST, campaigns.created_at DESC, campaigns.name"))
  }
  # When each campaign last changed, as its card shows: the newest edit to an open facility in
  # it or to its membership. { campaign_id => time }; never-updated campaigns are missing.
  def self.last_updated
    CampaignMembership.joins(:shelter).merge(Shelter.not_closed).group(:campaign_id)
                      .maximum(Arel.sql("GREATEST(shelters.updated_at, campaign_memberships.updated_at)"))
  end

  # Newest first by last_updated, never-updated ones last, then by name.
  def self.sort_by_updated(campaigns, updated = last_updated)
    campaigns.sort_by { |campaign| [ -(updated[campaign.id]&.to_f || -Float::INFINITY), campaign.name.downcase ] }
  end

  # Most recently active first (newest membership activity, then start date).
  scope :by_recent_activity, lambda {
    left_joins(:memberships).group(:id)
      .order(Arel.sql("MAX(campaign_memberships.updated_at) DESC NULLS LAST, campaigns.started_on DESC NULLS LAST, campaigns.name"))
  }

  def self.unique_slug(name, id = nil)
    base = name.to_s.parameterize.first(80).presence || "campaign"
    slug = base
    suffix = 2
    while where(slug: slug).where.not(id: id).exists?
      slug = "#{base}-#{suffix}"
      suffix += 1
    end
    slug
  end

  # Campaigns whose names match ignoring case and punctuation, or contain one another as whole words
  # ("Gaza" and "Gaza 2025"), so a new campaign doesn't repeat an existing one (bug bash 261023-001).
  def self.similar_to(name)
    words = ->(text) { text.to_s.downcase.gsub(/[^\p{Alnum}]+/, " ").strip }
    mine = words.(name)
    return [] if mine.length < 3
    all.order(:name).select do |campaign|
      theirs = words.(campaign.name)
      next false if theirs.length < 3
      shorter, longer = [ mine, theirs ].minmax_by(&:length)
      " #{longer} ".include?(" #{shorter} ")
    end
  end

  def to_param = slug

  # Archived campaigns are shown to the public as past ones.
  def past? = status == "archived"

  def status_label = I18n.t(status.to_s, scope: "campaign_statuses", default: STATUSES.fetch(status, status.to_s.humanize))

  # Moves every facility of another campaign into this one and removes the other (bug bash 261018-006).
  # A facility in both keeps one membership: the earlier join date, and both notes when they differ.
  # Returns the number of facilities moved in.
  def absorb!(other, name: nil)
    raise ArgumentError, "a campaign can't absorb itself" if other.id == id
    transaction do
      moved = 0
      other.memberships.each do |membership|
        if (mine = memberships.find_by(shelter_id: membership.shelter_id))
          notes = [ mine.notes, membership.notes ].map { |note| note.to_s.strip }.reject(&:blank?).uniq.join("\n\n").presence
          mine.update!(joined_at: [ mine.joined_at, membership.joined_at ].min, notes:)
          membership.destroy!
        else
          membership.update!(campaign: self)
          moved += 1
        end
      end
      self.started_on = [ started_on, other.started_on ].compact.min
      self.description = other.description if description.blank?
      other.reload.destroy!
      if name.present?
        self.name = name
        self.slug = Campaign.unique_slug(name, id)
      end
      save!
      moved
    end
  end
end
