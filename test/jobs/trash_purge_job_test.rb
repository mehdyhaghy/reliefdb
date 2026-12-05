require "test_helper"

class TrashPurgeJobTest < ActiveJob::TestCase
  setup { @admin = users(:bob) }

  def trash(record, days_ago)
    record.archive!(@admin)
    record.trash!(@admin)
    record.update_columns(trashed_at: days_ago.days.ago)
  end

  test "deletes only records trashed 30 or more days ago" do
    old_shelter = shelters(:first_shelter)
    old_item = items(:first_item)
    recent_item = items(:another_item)
    Need.create!(shelter: old_shelter, item: recent_item, urgency: 1)
    trash(old_shelter, 31)
    trash(old_item, 30)
    trash(recent_item, 29)
    archived = Shelter.create!(name: "Archived only", country: "HT")
    archived.archive!(@admin)

    assert_equal 2, TrashPurgeJob.perform_now
    assert_not Shelter.unscoped.exists?(old_shelter.id)
    assert_not Item.unscoped.exists?(old_item.id)
    assert Item.trashed.exists?(recent_item.id)
    assert Shelter.archived.exists?(archived.id)
    assert_equal 0, Condition.where(shelter_id: old_shelter.id).count
    assert_equal 0, TrashPurgeJob.perform_now
  end

  test "runs once a day across processes" do
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    trash(items(:first_item), 40)
    assert_equal 1, TrashPurgeJob.run_if_due
    trash(items(:another_item), 40)
    assert_nil TrashPurgeJob.run_if_due
    assert Item.trashed.exists?(items(:another_item).id)
  ensure
    Rails.cache = original
  end
end
