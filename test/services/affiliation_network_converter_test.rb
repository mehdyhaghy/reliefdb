require "test_helper"

class AffiliationNetworkConverterTest < ActiveSupport::TestCase
  setup do
    @a, @b = Shelter.order(:id).first(2)
    Item.where("TRIM(items.name) ILIKE ?", "Affiliation:%").find_each { |item| Condition.where(item_id: item.id).delete_all; item.delete }
    @coops = Item.create!(name: "Affiliation: Co-ops", notes: "Worker-owned businesses")
    @single = Item.create!(name: "Affiliation: One Member Network")
    @community = Item.create!(name: "Affiliation: Islamic Community")
    @solidarity = Item.create!(name: "Affiliation: Solidarity Economy")
    @regular = Item.create!(name: "Water, Bottled")
    @semicolon = Item.create!(name: "Affiliation; Edible Communities")
    [ @a, @b ].each { |shelter| Surplus.create!(shelter:, item: @semicolon) }
    [ @a, @b ].each { |shelter| Surplus.create!(shelter:, item: @coops, notes: "member since 2009") }
    Surplus.create!(shelter: @a, item: @single)
    [ @a, @b ].each { |shelter| Surplus.create!(shelter:, item: @community) }
    [ @a, @b ].each { |shelter| Surplus.create!(shelter:, item: @solidarity) }
    @existing = Campaign.create!(name: "Economic Solidarity and Cooperativism", status: "ongoing")
  end

  def converter = AffiliationNetworkConverter.new(logger: Logger.new(nil))

  test "affiliations with two or more facilities become networks; smaller ones are removed" do
    stub_const_merge(@solidarity.id => @existing.name) do
      result = converter.run
      assert_equal 3, result.networks
      assert_equal 1, result.merged
      assert_equal 1, result.removed
    end
    coops = Campaign.find_by!(legacy_item_id: @coops.id)
    assert coops.network?
    assert_equal "Co-ops", coops.name
    assert_equal "Worker-owned businesses", coops.description
    assert_equal [ @a.id, @b.id ].sort, coops.facilities.pluck(:id).sort
    assert_equal "member since 2009", coops.memberships.first.notes
    assert_equal "ongoing", coops.status, "networks are always on-going"
    assert Campaign.find_by!(legacy_item_id: @community.id).editors_only?, "identity communities start hidden"
    assert_not coops.editors_only?
    assert_equal [ @a.id, @b.id ].sort, @existing.reload.facilities.pluck(:id).sort, "merged into the campaign made by hand"
    assert_not Campaign.exists?(legacy_item_id: @single.id)
    assert_not Item.exists?(@coops.id)
    assert_not Item.exists?(@single.id)
    assert_not Condition.exists?(item_id: [ @coops.id, @single.id, @solidarity.id ])
    assert Item.exists?(@regular.id)
    assert_equal "Edible Communities", Campaign.find_by!(legacy_item_id: @semicolon.id).name, "typed with a semicolon"
  end

  test "dry run changes nothing and reports every affiliation" do
    report = CSV.parse(converter.report, headers: true)
    assert_equal 5, report.size
    assert_equal "remove", report.find { |row| row["item_id"] == @single.id.to_s }["action"]
    assert_no_difference -> { Campaign.count } do
      converter.run(dry_run: true)
    end
    assert Item.exists?(@coops.id)
  end

  test "editors-only networks are hidden from the public" do
    converter.run
    hidden = Campaign.find_by!(legacy_item_id: @community.id)
    assert_not_includes Campaign.visible_to(nil), hidden
    assert_includes Campaign.visible_to(users(:bob)), hidden
  end

  private

  def stub_const_merge(map)
    original = AffiliationNetworkConverter::MERGE_INTO
    AffiliationNetworkConverter.send(:remove_const, :MERGE_INTO)
    AffiliationNetworkConverter.const_set(:MERGE_INTO, map)
    yield
  ensure
    AffiliationNetworkConverter.send(:remove_const, :MERGE_INTO)
    AffiliationNetworkConverter.const_set(:MERGE_INTO, original)
  end
end
