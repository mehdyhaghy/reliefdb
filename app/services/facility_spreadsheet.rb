require "caxlsx"

# Full facility export for admins as an Excel workbook (caxlsx, MIT): every facility,
# including closed and private ones and the private contact fields.
class FacilitySpreadsheet
  CELL_LIMIT = 32_000 # Excel holds at most 32,767 characters per cell
  CONTROL_CHARS = /[\u0000-\u0008\u000B\u000C\u000E-\u001F]/
  LABELS = { facility_type: Shelter::FacilityType, status: Shelter::Status, red_cross_status: Shelter::RedCrossStatus }.freeze
  # [header, column or lambda]
  COLUMNS = [
    [ "ID", :id ], [ "Name", :name ], [ "Organization", :organization ], [ "Type", :facility_type ], [ "Status", :status ],
    [ "Address", :address ], [ "Town", :town ], [ "County/Parish", :parish ], [ "State", :state ], [ "Country", :country ],
    [ "ZIP / Postal code", ->(s) { s.zip.presence } ],
    [ "Region", :region ], [ "Latitude", :latitude ], [ "Longitude", :longitude ], [ "Main phone", :main_phone ],
    [ "Website", :website ], [ "Email", :email ], [ "Client contact", :client_contact_name ],
    [ "Client address", :client_contact_address ], [ "Client phone", :client_contact_phone ], [ "Client email", :client_contact_email ],
    [ "Management contact", :mgt_contact ], [ "Management phone", :mgt_phone ], [ "Supply contact", :supply_contact ],
    [ "Supply phone", :supply_phone ], [ "Other contacts", :other_contacts ], [ "Hours", :hours ], [ "Eligibility", :eligibility ],
    [ "Areas served", :areas_served ], [ "Clients must bring", :clients_must_bring ], [ "Fee required", :is_fee_required ],
    [ "Fee amount", :fee_amount ], [ "Fee is for", :fee_is_for ], [ "Fee explanation", :fee_explanation ],
    [ "Payment forms", :payment_forms ], [ "Checks payable to", :make_payable_to ], [ "Waiting list (weeks)", :waiting_list ],
    [ "Waiting list notes", :waiting_list_explanation ], [ "Temporary/permanent", :temp_perm ],
    [ "Temporary/permanent notes", :temp_perm_explanation ], [ "Planned end date", :planned_enddate ], [ "Capacity", :capacity ],
    [ "Current population", :current_population ], [ "Workers", :workers ], [ "Red Cross status", :red_cross_status ],
    [ "Mission", :mission ], [ "Notes", :notes ], [ "Info source", :info_source ]
  ].freeze

  def initialize(scope = Shelter.all, facility_url: nil)
    @scope = scope
    @facility_url = facility_url
  end

  def render
    package = Axlsx::Package.new
    package.workbook.add_worksheet(name: "Facilities") do |sheet|
      header = sheet.styles.add_style(b: true, bg_color: "17665B", fg_color: "FFFFFF")
      headers = COLUMNS.map(&:first) + [ "Campaigns", "Offers", "Needs", "Created", "Updated", "Updated by", "Facility URL" ]
      sheet.add_row headers, style: header
      types = COLUMNS.map { |_, column| %i[id latitude longitude fee_amount waiting_list capacity current_population workers].include?(column) ? nil : :string } +
              [ :string ] * 3 + [ :time, :time, :string, :string ]
      @scope.order(:id).includes(:campaigns, :updated_by_user).find_in_batches(batch_size: 500) do |batch|
        items = items_by_facility(batch.map(&:id))
        batch.each do |s|
          row = COLUMNS.map { |_, column| value(s, column) }
          row += [ s.campaigns.map(&:name).sort.join("; "), items.dig(s.id, "Surplus")&.join("; "), items.dig(s.id, "Need")&.join("; "),
                   s.created_at, s.updated_at, s.updated_by_user&.login, @facility_url&.call(s) ]
          sheet.add_row row.map { |cell| cell.is_a?(String) ? clean(cell) : cell }, types: types
        end
      end
      sheet.auto_filter = "A1:#{Axlsx.cell_r(headers.size - 1, 0)}"
      sheet.sheet_view.pane { |pane| pane.state = :frozen; pane.top_left_cell = "C2"; pane.x_split = 2; pane.y_split = 1 }
    end
    package.to_stream.read
  end

  private

  def value(shelter, column)
    return column.call(shelter) if column.respond_to?(:call)
    return LABELS[column].levels[shelter.read_attribute(column).to_i] if LABELS.key?(column)
    raw = shelter.read_attribute(column)
    raw.is_a?(BigDecimal) ? raw.to_f : raw
  end

  def clean(text)
    text.gsub(CONTROL_CHARS, "").gsub(/\r\n?/, "\n").strip.first(CELL_LIMIT)
  end

  # { shelter_id => { "Surplus" => [item names], "Need" => [...] } }
  def items_by_facility(ids)
    Condition.joins(:item).where(shelter_id: ids).order("items.name").pluck(:shelter_id, :type, "items.name")
             .each_with_object(Hash.new { |h, k| h[k] = Hash.new { |hh, kk| hh[kk] = [] } }) do |(id, type, name), out|
      out[id][type] << name unless out[id][type].include?(name)
    end
  end
end
