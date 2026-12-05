# Figures for the admin activity dashboard.
class ActivityReport
  CLOSED = 3

  def initialize(now: Time.current)
    @now = now
  end

  # { label => count } in the current interface language.
  def tiles
    open = Shelter.where.not(status: CLOSED)
    {
      facilities: Shelter.count,
      open_facilities: open.count,
      updated_7_days: Shelter.where(updated_at: 7.days.ago(@now)..).count,
      updated_30_days: Shelter.where(updated_at: 30.days.ago(@now)..).count,
      stale_open: open.where(updated_at: ...90.days.ago(@now)).or(open.where(updated_at: nil)).count,
      conditions_changed_7_days: Condition.joins(:shelter).where(updated_at: 7.days.ago(@now)..).count,
      new_accounts_30_days: User.where(created_at: 30.days.ago(@now)..).count,
      active_editors_30_days: History.where(timestamp: 30.days.ago(@now)..).distinct.count(:updated_by_id)
    }.transform_keys { |key| I18n.t(key, scope: "activity_report.tiles") }
  end

  # [[date, count]] for each of the last `days` days (oldest first).
  def facility_updates_per_day(days: 30)
    counts = Shelter.where(updated_at: (days - 1).days.ago(@now).beginning_of_day..)
                    .group(Arel.sql("DATE(updated_at)")).count
    (0...days).map { |offset| (@now.to_date - (days - 1 - offset)) }.map { |date| [ date, counts[date].to_i ] }
  end

  def recent_changes(limit: 50)
    History.includes(:updated_by_user).order(timestamp: :desc).limit(limit).to_a
  end

  def top_editors(limit: 10)
    History.where(timestamp: 30.days.ago(@now)..).group(:updated_by_id).order(Arel.sql("COUNT(*) DESC")).limit(limit).count
           .map { |user_id, count| [ User.find_by(id: user_id), count ] }
  end

  def top_searches(limit: 15)
    SearchTerm.where(last_searched_at: 30.days.ago(@now)..).order(searches_count: :desc, last_searched_at: :desc).limit(limit)
  end
end
