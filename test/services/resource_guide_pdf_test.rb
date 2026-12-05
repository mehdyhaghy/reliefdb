require "test_helper"

class ResourceGuidePdfTest < ActiveSupport::TestCase
  test "renders a PDF for the selected facilities" do
    pdf = ResourceGuidePdf.new(Shelter.order(:id), subtitle: "State: LA").render
    assert pdf.start_with?("%PDF-")
    assert_operator pdf.bytesize, :>, 1000
  end

  test "treats facility text as plain text, not Typst markup" do
    shelter = Shelter.first
    shelter.update_columns(name: "#panic(\"x\") *bold* [link] $math$ \\ test", notes: "= Heading\n#import \"/etc\"", status: 1, facility_type: 1)
    pdf = ResourceGuidePdf.new(Shelter.where(id: shelter.id)).render
    assert pdf.start_with?("%PDF-")
  end

  test "payload groups by state and reports the total" do
    guide = ResourceGuidePdf.new(Shelter.all)
    data = guide.payload(Shelter.limit(1).to_a, 5)
    assert data[:truncated]
    assert_equal 5, data[:total]
    assert_equal 1, data[:states].sum { |state| state[:facilities].size }
    assert data[:states].first[:facilities].first.key?(:services)
  end

  test "leaves out closed and private facilities" do
    open_one = Shelter.first
    open_one.update_columns(status: 1, facility_type: 1)
    closed = Shelter.create!(name: "Closed Pantry", town: "Austin", state: "TX", country: "US", status: 3, facility_type: 1)
    private_one = Shelter.create!(name: "Private Household", town: "Austin", state: "TX", country: "US", status: 1, facility_type: 13)
    ids = ResourceGuidePdf.new(Shelter.all).listed(Shelter.where(id: [ open_one, closed, private_one ].map(&:id))).pluck(:id)
    assert_equal [ open_one.id ], ids
  end

  test "prints each facility in full: notes with their paragraphs, every service and campaign" do
    shelter = Shelter.first
    shelter.update_columns(hours: "N/A", eligibility: "Unknown", main_phone: "555-123-4567", status: 0, waiting_list: 2,
                           make_payable_to: "Food Bank Inc", clients_must_bring: "ID", client_contact_name: "Ana",
                           notes: "First line\r\n=====\r\nSecond line\n\n\n\nThird " + ("word " * 200))
    campaign = Campaign.create!(name: "2025 Texas Flooding", status: "active")
    campaign.memberships.create!(shelter: shelter)
    services = (1..14).map { |i| "Service #{i}" }
    guide = ResourceGuidePdf.new(Shelter.all)
    entry = guide.send(:facility_data, shelter.reload, services, guide.send(:campaigns_by_facility, [ shelter.id ]).fetch(shelter.id))
    labels = entry[:lines].map(&:first)
    assert_equal [ "Phone", "Contact", "Bring", "Waiting list", "Checks payable to" ], labels & [ "Phone", "Contact", "Bring", "Waiting list", "Checks payable to" ]
    assert_not_includes labels, "Hours"
    assert_not_includes labels, "Eligibility"
    assert_not_includes entry[:meta], "Unknown"
    assert_equal [ "First line", "", "Second line", "" ], entry[:notes].first(4)
    assert entry[:notes].last.end_with?("word")
    assert_equal 14, entry[:services].size
    assert_equal [ "2025 Texas Flooding" ], entry[:campaigns]
  end

  test "leaves out archived facilities and archived items, even from an admin's list that shows them" do
    open_one, archived = Shelter.first(2)
    [ open_one, archived ].each { |s| s.update_columns(status: 1, facility_type: 1) }
    archived.update_columns(archived_at: Time.current)
    ids = ResourceGuidePdf.new(Shelter.all).listed(Shelter.with_archived.where(id: [ open_one.id, archived.id ])).pluck(:id)
    assert_equal [ open_one.id ], ids
    kept, hidden = Item.first(2)
    Surplus.create!(shelter_id: open_one.id, item_id: kept.id)
    Surplus.create!(shelter_id: open_one.id, item_id: hidden.id)
    hidden.update_columns(archived_at: Time.current)
    services = ResourceGuidePdf.new(Shelter.all).send(:services_by_facility, [ open_one.id ]).fetch(open_one.id, [])
    assert_not_includes services, hidden.name
  end
end
