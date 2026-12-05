require "csv"

# Turns legacy "Affiliation: …" pseudo-items (co-ops, mutual aid groups, relief networks) into
# network campaigns, as LegacyCampaignConverter did for "Support for Named Disaster: …" items.
# Each facility's records of the item become its membership in the network (keeping their notes
# and dates); the records and the item are then removed. Items with fewer than two facilities
# are only removed. Run with dry_run: true first: nothing is changed, and the report lists
# every item with what would happen to it.
class AffiliationNetworkConverter
  PREFIX = /\A\s*Affiliation[:;]\s*/i
  MIN_FACILITIES = 2
  # Networks are always on-going (bug bash 261018-004); the report still shows recent activity.
  MEMBERS_WITHIN = 3.years
  # Affiliations already made into a campaign by hand: their facilities join that campaign.
  MERGE_INTO = { 5175 => "Economic Solidarity and Cooperativism" }.freeze
  # Communities that could be targeted: their networks start hidden from the public (editors only).
  SENSITIVE = /\b(black|african|afro|islam\w*|muslim\w*|jewish|judaism|indigenous|native\w*|first\snations|tribal|tribes?|houma|
                 immigra\w*|refugee\w*|migrant\w*|undocumented|latin[oax]\w*|hispanic|asian|lgbt\w*|queer|gay|lesbian|transgender|
                 decoloni\w*|anti-racis\w*|anti-colonial\w*|casa)\b/xi
  # Well-known relief organizations whose names match SENSITIVE but which are public anyway.
  PUBLIC_ORGANIZATIONS = /UNHCR|NECHAMA|ICNA\sRelief|Jewish\sFamily\sService|American\sJewish\sWorld|American\sRefugee\sCommittee|
                          Islamic\sRelief|Muslim\sAid|Muslim\sHANDS|La\sVia\sCampesina/xi
  REPORT_HEADERS = %w[item_id item_name action campaign status editors_only facilities records last_record_update members_updated_3y].freeze

  Result = Struct.new(:networks, :merged, :removed, :memberships, :records_removed, keyword_init: true)

  def initialize(now: Time.current, logger: Rails.logger)
    @now = now
    @logger = logger
  end

  def items
    # "Affiliation; Edible Communities" was typed with a semicolon.
    Item.where("TRIM(items.name) ILIKE ? OR TRIM(items.name) ILIKE ?", "Affiliation:%", "Affiliation;%").order(:id).to_a
  end

  def self.network_name(item_name) = item_name.to_s.sub(PREFIX, "").squish.first(200)

  # One row per item: what the run does with it.
  def plan
    items.map do |item|
      records = Condition.where(item_id: item.id)
      shelter_ids = records.distinct.pluck(:shelter_id) & Shelter.where(id: records.select(:shelter_id)).pluck(:id)
      last_record = records.maximum(:updated_at)
      members_recent = Shelter.where(id: shelter_ids).where(updated_at: (@now - MEMBERS_WITHIN)..).count
      merge = MERGE_INTO[item.id] && Campaign.find_by(name: MERGE_INTO[item.id])
      action = if merge then "merge"
      elsif shelter_ids.size >= MIN_FACILITIES then "network"
      else "remove"
      end
      name = merge ? merge.name : self.class.network_name(item.name)
      { item:, shelter_ids:, records: records.count, action:, merge:, name:, last_record:, members_recent:,
        status: (action == "network" ? "ongoing" : merge&.status),
        editors_only: action == "network" && name.match?(SENSITIVE) && !name.match?(PUBLIC_ORGANIZATIONS) }
    end
  end

  def report(rows = plan)
    CSV.generate do |csv|
      csv << REPORT_HEADERS
      rows.each do |row|
        csv << [ row[:item].id, row[:item].name.squish, row[:action], (row[:name] unless row[:action] == "remove"), row[:status],
                 row[:editors_only], row[:shelter_ids].size, row[:records], row[:last_record]&.to_date, row[:members_recent] ]
      end
    end
  end

  def run(dry_run: false, rows: plan)
    result = Result.new(networks: 0, merged: 0, removed: 0, memberships: 0, records_removed: 0)
    ActiveRecord::Base.transaction do
      rows.each do |row|
        item = row[:item]
        records = Condition.where(item_id: item.id).order(:created_at, :id).to_a
        campaign = case row[:action]
        when "merge" then row[:merge].tap { result.merged += 1 }
        when "network" then create_network(item, row, records).tap { result.networks += 1 }
        end
        result.removed += 1 if row[:action] == "remove"
        result.memberships += add_members(campaign, records) if campaign
        result.records_removed += Condition.where(item_id: item.id).delete_all
        item.categories.clear
        item.delete
      end
      raise ActiveRecord::Rollback if dry_run
    end
    @logger.info("Affiliation conversion#{' (dry run)' if dry_run}: #{result.to_h}")
    result
  end

  private

  def create_network(item, row, records)
    Campaign.find_or_create_by!(legacy_item_id: item.id) do |campaign|
      campaign.name = row[:name]
      campaign.slug = Campaign.unique_slug(row[:name])
      campaign.description = item.notes.to_s.strip.first(5000).presence
      campaign.status = row[:status]
      campaign.network = true
      campaign.editors_only = row[:editors_only]
      campaign.started_on = records.map { |record| record.created_at || record.updated_at }.compact.min&.to_date
      campaign.updated_by_id = item[:updated_by_id]
    end
  end

  # Same as the disaster conversion: one membership per facility, joined when its first record
  # was made, with the records' notes.
  def add_members(campaign, records)
    added = 0
    records.group_by(&:shelter_id).each do |shelter_id, own|
      next unless Shelter.exists?(shelter_id)
      membership = campaign.memberships.find_or_initialize_by(shelter_id: shelter_id)
      membership.joined_at = [ membership.joined_at, *own.map { |r| r.created_at || r.updated_at } ].compact.min || @now
      notes = own.map { |r| r.notes.to_s.strip }.reject(&:blank?).uniq
      membership.notes = ([ membership.notes.presence ] + notes).compact.uniq.join("\n\n").first(2000).presence
      membership.updated_at = [ membership.updated_at, *own.map(&:updated_at) ].compact.max || @now
      membership.save!
      added += 1
    end
    added
  end
end
