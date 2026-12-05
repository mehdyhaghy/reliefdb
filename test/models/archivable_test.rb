require "test_helper"

class ArchivableTest < ActiveSupport::TestCase
  setup do
    @admin = users(:bob)
    @shelter = shelters(:first_shelter)
    @item = items(:first_item)
  end

  def history_for(record)
    History.where(objtype: record.class.name, objid: record.id).order(:id).pluck(:update_desc)
  end

  def join_rows(table, column, id)
    ActiveRecord::Base.connection.select_value("SELECT COUNT(*) FROM #{table} WHERE #{column} = #{id.to_i}").to_i
  end

  test "archived records are hidden by default and listed with_archived until trashed" do
    @shelter.archive!(@admin)
    assert_not Shelter.exists?(@shelter.id)
    assert Shelter.archived.exists?(@shelter.id)
    assert Shelter.with_archived.exists?(@shelter.id)

    @shelter.trash!(@admin)
    assert @shelter.trashed?
    assert @shelter.archived?
    assert_not Shelter.exists?(@shelter.id)
    assert_not Shelter.archived.exists?(@shelter.id)
    assert_not Shelter.with_archived.exists?(@shelter.id)
    assert Shelter.trashed.exists?(@shelter.id)
    assert_equal (@shelter.trashed_at + 30.days).to_date, @shelter.deletes_on

    @shelter.restore_from_trash!(@admin)
    assert Shelter.archived.exists?(@shelter.id)
    assert_not Shelter.trashed.exists?(@shelter.id)
  end

  test "with_archived lists live and archived items, not trashed ones" do
    other = items(:another_item)
    @item.archive!(@admin)
    other.archive!(@admin)
    other.trash!(@admin)
    ids = Item.with_archived.pluck(:id)
    assert_includes ids, @item.id
    assert_not_includes ids, other.id
    assert_equal Item.count + 1, ids.size
  end

  test "trash_expired holds records trashed more than 30 days ago" do
    @shelter.archive!(@admin)
    @shelter.trash!(@admin)
    assert_not Shelter.trash_expired.exists?(@shelter.id)
    @shelter.update_columns(trashed_at: 31.days.ago)
    assert Shelter.trash_expired.exists?(@shelter.id)
  end

  test "purge deletes a facility with its needs, editors and campaigns" do
    Need.create!(shelter: @shelter, item: @item, urgency: 1)
    @shelter.users << @admin
    campaign = Campaign.create!(name: "Purge test campaign", status: "active")
    CampaignMembership.create!(campaign: campaign, shelter: @shelter)
    @shelter.archive!(@admin)
    @shelter.trash!(@admin)

    Shelter.trashed.find(@shelter.id).purge!
    assert_not Shelter.unscoped.exists?(@shelter.id)
    assert_equal 0, Condition.where(shelter_id: @shelter.id).count
    assert_equal 0, CampaignMembership.where(shelter_id: @shelter.id).count
    assert_equal 0, join_rows("shelters_users", "shelter_id", @shelter.id)
  end

  test "purge deletes an item with its needs and categories" do
    Need.create!(shelter: @shelter, item: @item, urgency: 1)
    @item.categories << categories(:another_category)
    @item.archive!(@admin)
    @item.trash!(@admin)

    Item.trashed.find(@item.id).purge!(@admin)
    assert_not Item.unscoped.exists?(@item.id)
    assert_equal 0, Condition.where(item_id: @item.id).count
    assert_equal 0, join_rows("categories_items", "item_id", @item.id)
  end

  test "archive, trash, restore and delete are recorded in the history" do
    @item.archive!(@admin)
    @item.trash!(@admin)
    @item.restore_from_trash!(@admin)
    @item.trash!(@admin)
    Item.trashed.find(@item.id).purge!
    assert_equal [ "<b>Archived</b>", "<b>Moved to trash</b>", "<b>Restored from trash</b>", "<b>Moved to trash</b>", "<b>Deleted</b>" ],
                 history_for(@item)
    assert_equal [ @admin.id ], History.where(objtype: "Item", objid: @item.id).distinct.pluck(:updated_by_id)
  end
end
