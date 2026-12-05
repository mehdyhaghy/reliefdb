require "open3"

# Renders the facility Resource Guide with Typst (Apache-2.0) using the bundled Go fonts (BSD-3).
class ResourceGuidePdf
  class Error < StandardError; end

  # A printed guide is for people on the ground who will not go online, so each facility is
  # printed in full (bug bash 261011-44, as the old site's resource book). Large lists keep
  # the most recently updated facilities.
  MAX_FACILITIES = 2000
  MAX_PAGES = 1000
  # Values that carry no information in print.
  FILLER = /\A(n\/?a|none|unknown|not provided|don'?t know|not sure|-+|\?+|0)\z/i
  TEMPLATE = Rails.root.join("app/pdfs/resource_guide.typ")
  FONT_DIR = Rails.root.join("vendor/fonts/go")
  def initialize(scope, title: "Resource Guide of Social Services", subtitle: "", site_url: ENV.fetch("PUBLIC_SITE_URL", ""), max_pages: MAX_PAGES)
    @scope = scope
    @max_pages = max_pages
    @title = title
    @subtitle = subtitle
    @site_url = site_url.to_s.sub(%r{\Ahttps?://}, "")
    @origin = site_url.to_s.delete_suffix("/").presence
  end

  # The scope's own order picks which facilities fit (callers pass newest first); the guide
  # then reads as a directory. Over the page limit, it re-renders with proportionally fewer.
  def render
    scope = listed(@scope)
    total = scope.count(:all)
    chosen = scope.limit(MAX_FACILITIES).to_a
    pdf = nil
    4.times do
      pdf = compile(chosen.sort_by { |f| directory_key(f) }, total)
      pages = self.class.page_count(pdf)
      break if pages <= @max_pages || chosen.size <= 1
      chosen = chosen.first([ (chosen.size * @max_pages * 0.95 / pages).floor, 1 ].max)
    end
    pdf
  end

  def self.page_count(pdf)
    pdf.scan(%r{/Type\s*/Page(?![s\w])}).size
  end

  def compile(facilities, total)
    Dir.mktmpdir("resource-guide") do |dir|
      FileUtils.cp(TEMPLATE, File.join(dir, "guide.typ"))
      File.write(File.join(dir, "data.json"), payload(facilities, total).to_json)
      output = File.join(dir, "guide.pdf")
      _out, err, status = Open3.capture3("timeout", "120", typst, "compile", "--root", dir, "--ignore-system-fonts",
                                         "--font-path", FONT_DIR.to_s, "--input", "data=data.json",
                                         File.join(dir, "guide.typ"), output)
      raise Error, "Typst failed: #{err.strip.first(500)}" unless status.success? && File.size?(output)
      File.binread(output)
    end
  end

  # Closed, archived and trashed facilities and private or internal records are left out of
  # the printed guide, even when an admin's list shows archived ones.
  def listed(scope)
    scope.where(archived_at: nil, trashed_at: nil).where.not(status: MapController::CLOSED)
         .where("COALESCE(shelters.facility_type, 0) NOT IN (?)", MapController::PRIVATE_TYPES)
  end

  def payload(facilities, total)
    ids = facilities.map(&:id)
    services = services_by_facility(ids)
    campaigns = campaigns_by_facility(ids)
    states = facilities.group_by { |f| state_name(f) }.map do |state, rows|
      { name: state, facilities: rows.map { |facility| facility_data(facility, services.fetch(facility.id, []), campaigns.fetch(facility.id, [])) } }
    end
    {
      title: @title,
      subtitle: @subtitle.to_s,
      site_url: @site_url,
      generated_at: Time.current.strftime("%B %-d, %Y"),
      total: total,
      count: facilities.size,
      truncated: total > facilities.size,
      states: states
    }
  end

  private

  def typst
    ENV.fetch("TYPST_BIN", "typst")
  end

  def directory_key(f)
    state = state_name(f)
    state = "" if state == "Other locations"
    town = f.town.to_s.strip.downcase
    [ state.empty? ? 1 : 0, state, town.empty? ? 1 : 0, town, f.name.to_s.downcase, f.id ]
  end

  # US facilities group by state; others by country.
  def state_name(f)
    state = f.state.to_s.strip.upcase.presence
    country = f.country.to_s.upcase.presence
    return "Nationwide" if state == Shelter::NATIONWIDE && country == "US"
    return state if state && country.in?([ nil, "US" ])
    country && country != "US" ? Country.name_for(country) : (state || "Other locations")
  end

  def facility_data(f, services, campaigns = [])
    type = f.facility_type.to_s
    status = f.status.to_s
    {
      name: f.name.to_s.strip,
      organization: clean(f.organization).to_s,
      meta: [ (type unless f.read_attribute(:facility_type).to_i.zero?), (status unless f.read_attribute(:status).to_i.zero?) ].compact.join(" · "),
      address: address(f),
      lines: pairs(
        "Phone" => clean(f.main_phone) || clean(f.client_contact_phone), "Contact" => clean(f.client_contact_name),
        "Email" => clean(f.client_contact_email) || clean(f.public_email), "Web" => website(f),
        "Hours" => clean(f.hours), "Serves" => clean(f.areas_served), "Eligibility" => clean(f.eligibility),
        "Bring" => clean(f.clients_must_bring), "Waiting list" => waiting_list(f), "Fee" => fee(f),
        "Checks payable to" => clean(f.make_payable_to), "Service" => service_term(f)
      ),
      notes: note_lines(f.notes),
      services: services,
      campaigns: campaigns,
      url: (@origin ? "#{@origin}/shelters/#{f.id}" : ""),
      updated: f.updated_at&.strftime("%b %-d, %Y").to_s
    }
  end

  def clean(value)
    text = value.to_s.strip.gsub(/\s*\r?\n\s*/, "; ")
    text unless text.empty? || text.match?(FILLER)
  end

  def pairs(hash)
    hash.filter_map { |label, value| [ label, value ] if value.present? }
  end

  def address(f)
    street = clean(f.client_contact_address) || clean(f.address)
    place = [ clean(f.town), [ clean(f.state), f.zip.presence ].compact.join(" ").presence ].compact.join(", ")
    [ street, place.presence ].compact.join(", ")
  end

  def website(f)
    url = clean(f.website)
    url&.sub(%r{\Ahttps?://}i, "")&.delete_suffix("/") unless url.nil? || url.match?(%r{\A(https?:/*)?\z}i)
  end

  def fee(f)
    return unless f.fee_is_required?
    [ fee_amount(f) || "Yes", clean(f.fee_is_for), clean(f.fee_explanation) ].compact.join(", ")
  end

  def waiting_list(f)
    return unless f.waiting_list.to_i.positive?
    [ "#{f.waiting_list} weeks", clean(f.waiting_list_explanation) ].compact.join(", ")
  end

  def service_term(f)
    return unless f.temp_perm.to_s.in?(%w[Temporary Permanent])
    f.temporary_service? && f.planned_enddate.present? ? "Temporary, until #{f.planned_enddate.strftime("%b %-d, %Y")}" : f.temp_perm
  end

  # The notes in full, line by line ("" between paragraphs), without divider lines like "=====".
  def note_lines(notes)
    text = @origin ? LegacySiteLinks.rewrite(notes.to_s, @origin) : notes.to_s
    lines = text.gsub(/\r\n?/, "\n").split("\n").map { |line| line.gsub(/([-=_*~])\1{3,}/, " ").squish }
    lines = lines.chunk_while { |a, b| a.present? == b.present? }.flat_map { |run| run.first.present? ? run : [ "" ] }
    lines = lines.drop_while(&:empty?).reverse.drop_while(&:empty?).reverse
    lines.join(" ").match?(FILLER) ? [] : lines
  end

  def fee_amount(f)
    ActiveSupport::NumberHelper.number_to_currency(f.fee_amount) if f.fee_amount.to_f.positive?
  end

  def campaigns_by_facility(ids)
    return {} if ids.empty?
    CampaignMembership.joins(:campaign).where(shelter_id: ids).order("campaigns.name")
                      .pluck(:shelter_id, "campaigns.name").group_by(&:first).transform_values { |rows| rows.map(&:last).uniq }
  end

  def services_by_facility(ids)
    return {} if ids.empty?
    # Archived items are left out too.
    Surplus.joins(:item).merge(Item.public_only).merge(Item.without_coordination).where(shelter_id: ids, items: { archived_at: nil, trashed_at: nil }).order(Arel.sql(ApplicationRecord.blank_last_sort("items.name")))
           .pluck(:shelter_id, "items.name").group_by(&:first).transform_values { |rows| rows.map(&:last).uniq }
  end
end
