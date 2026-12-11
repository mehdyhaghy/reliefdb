# Numbers for Admin › Visitor stats over a date range, compared with the period just before it.
class VisitorStatsReport
  PRESETS = %w[today yesterday 7d 28d 90d this_month last_month 12m].freeze
  DEFAULT_PRESET = "today".freeze
  # Names for the Languages panel (admin pages are English only); other codes show as the code.
  LANGUAGE_NAMES = { "en" => "English", "es" => "Spanish", "fr" => "French", "ht" => "Haitian Creole", "pt" => "Portuguese",
                     "ne" => "Nepali", "hi" => "Hindi", "ar" => "Arabic", "uk" => "Ukrainian", "ru" => "Russian", "tr" => "Turkish",
                     "zh" => "Chinese", "vi" => "Vietnamese", "ko" => "Korean", "ja" => "Japanese", "tl" => "Tagalog", "fil" => "Filipino",
                     "de" => "German", "it" => "Italian", "pl" => "Polish", "nl" => "Dutch", "fa" => "Persian", "ur" => "Urdu",
                     "bn" => "Bengali", "so" => "Somali", "sw" => "Swahili" }.freeze
  MAX_DAYS = 400
  TOP = 10
  # New page views arrive every VisitorStatsJob::CHECK_EVERY, so a part of the report is kept that
  # long: reloading the page or switching tabs does not run every query again.
  CACHE_FOR = 5.minutes

  Totals = Struct.new(:visitors, :visits, :pageviews, :pages_per_visit, :avg_duration, :bounce_rate, keyword_init: true)

  attr_reader :from, :to, :preset, :zone

  # Visits from admins' and editors' browsers are left out unless staff: "show" (bug bash 261015-02, 261017-023).
  def hide_staff? = @hide_staff

  # params: preset, or from and to (YYYY-MM-DD, in the stats time zone).
  def initialize(params, zone: VisitorLogIngest.zone, today: nil)
    @zone = zone
    @today = today || zone.today
    @hide_staff = params[:staff].to_s != "show"
    @preset = params[:from].present? || params[:to].present? ? "custom" : params[:range].to_s.presence_in(PRESETS) || DEFAULT_PRESET
    @from, @to = @preset == "custom" ? custom_dates(params) : preset_dates(@preset)
  end

  def days = (@to - @from).to_i + 1
  def hourly? = days == 1
  def previous_from = @from - days
  def previous_to = @from - 1

  def totals = @totals ||= cached(:totals) { totals_for(range).to_h }.then { |values| Totals.new(**values) }
  def previous_totals = @previous_totals ||= cached(:previous_totals) { totals_for(range(previous_from, previous_to)).to_h }.then { |values| Totals.new(**values) }

  # Percent change from the previous period; nil when there is nothing to compare with.
  def change(metric)
    before = previous_totals[metric].to_f
    now = totals[metric].to_f
    before.zero? ? nil : ((now - before) / before * 100).round
  end

  # [[time, visitors, page views]] for each day, or each hour of a single day.
  def series
    @series ||= begin
      unit = hourly? ? "hour" : "day"
      counts = cached(:series) do
        [ bucket_counts(visits, "stat_visits.started_at", unit, "COUNT(DISTINCT visitor_key)").transform_keys(&:to_i),
          bucket_counts(pageviews, "stat_pageviews.occurred_at", unit, "COUNT(*)").transform_keys(&:to_i) ]
      end
      visitors, views = counts
      buckets.map { |time| [ time, visitors[time.to_i].to_i, views[time.to_i].to_i ] }
    end
  end

  def top_pages
    @top_pages ||= cached(:top_pages) do
      pageviews.where(occurred_at: range).group(:path)
        .order(Arel.sql("COUNT(*) DESC"), :path).limit(TOP).pluck(:path, Arel.sql("COUNT(*)"), Arel.sql("COUNT(DISTINCT stat_visits.visitor_key)"))
    end
  end

  def entry_pages = grouped(:entry_path)
  def referrers = grouped(:referrer_host)
  def countries = grouped(:country)
  def languages = grouped(:language)
  def devices = grouped(:device)
  def browsers = grouped(:browser)
  def operating_systems = grouped(:os)

  # Visitors whose latest page view was in the last 30 minutes (as of the last log read).
  def active_now
    @active_now ||= cached(:active_now, by_range: false) { visits.where(ended_at: (Time.current - VisitorLogIngest::VISIT_GAP)..).distinct.count(:visitor_key) }
  end

  def last_page_view_at = @last_page_view_at ||= cached(:last_page_view_at, by_range: false) { StatPageview.maximum(:occurred_at) }

  private

  # One part of the report for this date range and staff choice, kept CACHE_FOR. Parts that do not
  # depend on the range (active now, last page view) share one entry per staff choice.
  def cached(part, by_range: true, &block)
    key = [ "visitor-stats/v1", part, @hide_staff ]
    key += [ @from.iso8601, @to.iso8601, @zone.tzinfo.identifier ] if by_range
    Rails.cache.fetch(key, expires_in: CACHE_FOR, &block)
  end

  def preset_dates(preset)
    case preset
    when "today" then [ @today, @today ]
    when "yesterday" then [ @today - 1, @today - 1 ]
    when "7d" then [ @today - 6, @today ]
    when "90d" then [ @today - 89, @today ]
    when "this_month" then [ @today.beginning_of_month, @today ]
    when "last_month" then [ @today.prev_month.beginning_of_month, @today.prev_month.end_of_month ]
    when "12m" then [ @today - 364, @today ]
    else [ @today - 27, @today ]
    end
  end

  def custom_dates(params)
    to = parse_date(params[:to]) || @today
    from = parse_date(params[:from]) || to - 27
    from, to = to, from if from > to
    to = [ to, @today ].min
    from = [ from, to - (MAX_DAYS - 1) ].max
    [ [ from, to ].min, to ]
  end

  def parse_date(value)
    Date.iso8601(value.to_s)
  rescue Date::Error
    nil
  end

  def range(from = @from, to = @to) = @zone.local(from.year, from.month, from.day)...@zone.local(to.year, to.month, to.day).tomorrow

  # Visit duration averages visits of two or more pages: a one-page visit has no end time to measure,
  # so counting it as 0 seconds made the average look tiny.
  def totals_for(period)
    row = visits.where(started_at: period).pick(Arel.sql("COUNT(DISTINCT visitor_key)"), Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(pageviews), 0)"),
                      Arel.sql("COALESCE(AVG(EXTRACT(EPOCH FROM ended_at - started_at)) FILTER (WHERE pageviews > 1), 0)"), Arel.sql("COUNT(*) FILTER (WHERE pageviews = 1)"))
    visitors, count, pageviews, duration, bounces = row.map(&:to_f)
    Totals.new(visitors: visitors.to_i, visits: count.to_i, pageviews: pageviews.to_i,
               pages_per_visit: count.zero? ? 0 : (pageviews / count).round(1), avg_duration: duration.round,
               bounce_rate: count.zero? ? 0 : (bounces / count * 100).round)
  end

  def visits = @hide_staff ? StatVisit.where(staff: false) : StatVisit.all
  def pageviews = @hide_staff ? StatPageview.joins(:visit).where(stat_visits: { staff: false }) : StatPageview.joins(:visit)

  # Local time zone buckets, as times in the stats zone.
  def bucket_counts(scope, column, unit, aggregate)
    tz = scope.connection.quote(@zone.tzinfo.identifier)
    local = "date_trunc('#{unit}', (#{column} AT TIME ZONE 'UTC') AT TIME ZONE #{tz})"
    scope.where(column => range).group(Arel.sql(local)).pluck(Arel.sql(local), Arel.sql(aggregate))
      .to_h { |time, count| [ @zone.local(time.year, time.month, time.day, time.hour), count ] }
  end

  def buckets
    start = range.first
    hourly? ? Array.new(24) { |i| start + i.hours } : (@from..@to).map { |date| @zone.local(date.year, date.month, date.day) }
  end

  # [[value, visits, visitors]] for one visit column, most visits first.
  def grouped(column)
    @grouped ||= {}
    @grouped[column] ||= cached(column) do
      visits.where(started_at: range).group(column).order(Arel.sql("COUNT(*) DESC"), column).limit(TOP)
        .pluck(column, Arel.sql("COUNT(*)"), Arel.sql("COUNT(DISTINCT visitor_key)"))
    end
  end
end
