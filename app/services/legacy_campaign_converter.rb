# Converts legacy "Support for Named Disaster: <name>" pseudo-items into campaigns.
# Every need/availability record of such an item becomes the facility's membership in
# the campaign (keeping its notes and date); the records and the item are then removed.
class LegacyCampaignConverter
  ITEM_PATTERN = /\ASupport for Named Disaster(?<ongoing>,\s*On-?going)?\s*:\s*(?<name>.+)\z/im

  Result = Struct.new(:campaigns, :memberships, :conditions_removed, :items_removed, keyword_init: true)

  def initialize(now: Time.current, logger: Rails.logger)
    @now = now
    @logger = logger
  end

  def self.campaign_name(item_name)
    match = item_name.to_s.squish.match(ITEM_PATTERN) or return
    match[:name].sub(/\s+Support\z/i, "").strip.presence
  end

  def items
    Item.where("items.name ILIKE ?", "Support for Named Disaster%").select { |item| self.class.campaign_name(item.name) }
  end

  def run(dry_run: false)
    result = Result.new(campaigns: 0, memberships: 0, conditions_removed: 0, items_removed: 0)
    ActiveRecord::Base.transaction do
      items.each do |item|
        conditions = Condition.where(item_id: item.id).order(:created_at, :id).to_a
        campaign = Campaign.find_or_initialize_by(legacy_item_id: item.id)
        if campaign.new_record?
          campaign.assign_attributes(attributes_for(item, conditions))
          campaign.save!
          result.campaigns += 1
        end
        conditions.group_by(&:shelter_id).each do |shelter_id, records|
          next unless Shelter.exists?(shelter_id)
          membership = campaign.memberships.find_or_initialize_by(shelter_id: shelter_id)
          membership.joined_at = [ membership.joined_at, *records.map { |r| r.created_at || r.updated_at } ].compact.min || @now
          notes = records.map { |r| r.notes.to_s.strip }.reject(&:blank?).uniq
          membership.notes = ([ membership.notes.presence ] + notes).compact.uniq.join("\n\n").presence
          membership.updated_at = records.map(&:updated_at).compact.max || @now
          membership.save!
          result.memberships += 1
        end
        result.conditions_removed += Condition.where(item_id: item.id).delete_all
        item.categories.clear
        item.delete
        result.items_removed += 1
      end
      raise ActiveRecord::Rollback if dry_run
    end
    @logger.info("Legacy campaign conversion#{' (dry run)' if dry_run}: #{result.to_h}")
    result
  end

  private

  def attributes_for(item, conditions)
    name = self.class.campaign_name(item.name)
    year = name[/\b(19[89]\d|20[0-4]\d)\b/, 1]&.to_i
    ongoing = item.name.match?(/On-?going/i) || year.nil?
    earliest = conditions.map { |c| c.created_at || c.updated_at }.compact.min
    # Dated responses from this year or last year are current; older ones are history.
    status = if ongoing then "ongoing"
    elsif year >= @now.year - 1 then "active"
    else "archived"
    end
    {
      name: name.first(200),
      slug: Campaign.unique_slug(name),
      description: item.notes.presence,
      status: status,
      started_on: earliest&.to_date || (Date.new(year, 1, 1) if year),
      updated_by_id: item[:updated_by_id]
    }
  end
end
