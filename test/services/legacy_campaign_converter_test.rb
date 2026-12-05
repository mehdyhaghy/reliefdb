require "test_helper"

class LegacyCampaignConverterTest < ActiveSupport::TestCase
  setup do
    @shelter, @other = Shelter.order(:id).first(2)
    @gaza = Item.create!(name: "Support for Named Disaster: Gaza: Help People Suffering from the Gaza Occupation", notes: "Gaza relief")
    @katrina = Item.create!(name: "Support for Named Disaster: 2005 Hurricane Katrina Support")
    @haiti = Item.create!(name: "Support for Named Disaster, On-going: Haiti")
    @regular = Item.create!(name: "Support for \"All\" Disasters")
    Surplus.create!(shelter: @shelter, item: @gaza, notes: "64 UN schools")
    Surplus.create!(shelter: @shelter, item: @katrina)
    Need.create!(shelter: @other, item: @katrina, urgency: 1, notes: "Needs volunteers")
    Surplus.create!(shelter: @other, item: @regular)
  end

  test "extracts campaign names" do
    assert_equal "Gaza: Help People Suffering from the Gaza Occupation", LegacyCampaignConverter.campaign_name(@gaza.name)
    assert_equal "2005 Hurricane Katrina", LegacyCampaignConverter.campaign_name(@katrina.name)
    assert_equal "Haiti", LegacyCampaignConverter.campaign_name(@haiti.name)
    assert_nil LegacyCampaignConverter.campaign_name(@regular.name)
  end

  test "turns items into campaigns with memberships and removes the items" do
    result = LegacyCampaignConverter.new(logger: Logger.new(nil)).run
    assert_equal 3, result.campaigns
    gaza = Campaign.find_by!(legacy_item_id: @gaza.id)
    assert_equal "Gaza relief", gaza.description
    assert_equal [ @shelter.id ], gaza.facilities.pluck(:id)
    assert_equal "64 UN schools", gaza.memberships.first.notes
    assert_equal "ongoing", gaza.status
    katrina = Campaign.find_by!(legacy_item_id: @katrina.id)
    assert_equal "archived", katrina.status
    assert_equal [ @shelter.id, @other.id ].sort, katrina.facilities.pluck(:id).sort
    assert_equal "ongoing", Campaign.find_by!(legacy_item_id: @haiti.id).status
    assert_not Item.exists?(@gaza.id)
    assert_not Condition.exists?(item_id: @katrina.id)
    assert Item.exists?(@regular.id), "regular items are kept"
  end

  test "dry run changes nothing and a second run is harmless" do
    LegacyCampaignConverter.new(logger: Logger.new(nil)).run(dry_run: true)
    assert_equal 0, Campaign.count
    assert Item.exists?(@gaza.id)
    LegacyCampaignConverter.new(logger: Logger.new(nil)).run
    assert_no_difference("Campaign.count") { LegacyCampaignConverter.new(logger: Logger.new(nil)).run }
  end
end
