# Drawing for Admin › Visitor stats: the visitors chart and the numbers on the tiles.
module StatsHelper
  CHART_WIDTH = 800
  CHART_HEIGHT = 220
  CHART_PAD = { left: 44, right: 12, top: 12, bottom: 28 }.freeze

  # Page views as an area and visitors as a line, one point per day (or hour), each with a
  # tooltip. Drawn on the server as SVG: no chart library.
  def stats_chart(series, hourly:)
    peak = [ series.map { |_, visitors, views| [ visitors, views ].max }.max.to_i, 1 ].max
    top = nice_ceiling(peak)
    plot_w = CHART_WIDTH - CHART_PAD[:left] - CHART_PAD[:right]
    plot_h = CHART_HEIGHT - CHART_PAD[:top] - CHART_PAD[:bottom]
    step = series.size > 1 ? plot_w.to_f / (series.size - 1) : 0
    x = ->(i) { (CHART_PAD[:left] + (series.size > 1 ? i * step : plot_w / 2.0)).round(1) }
    y = ->(value) { (CHART_PAD[:top] + plot_h - value.to_f / top * plot_h).round(1) }
    base = y.call(0)
    label = ->(time) { hourly ? l(time, format: "%-l %p") : l(time.to_date, format: :short) }

    views_line = series.each_with_index.map { |(_, _, views), i| "#{x.call(i)},#{y.call(views)}" }
    visitors_line = series.each_with_index.map { |(_, visitors, _), i| "#{x.call(i)},#{y.call(visitors)}" }
    every = [ (series.size / 7.0).ceil, 1 ].max

    tag.svg(class: "stats-chart", viewBox: "0 0 #{CHART_WIDTH} #{CHART_HEIGHT}", role: "img", "aria-label": t("admin.stats.index.chart_label")) do
      parts = (0..4).map do |n|
        value = top * n / 4
        tag.line(x1: CHART_PAD[:left], x2: CHART_WIDTH - CHART_PAD[:right], y1: y.call(value), y2: y.call(value), class: "stats-grid-line") +
          tag.text(number_with_delimiter(value), x: CHART_PAD[:left] - 6, y: y.call(value) + 4, class: "stats-axis", "text-anchor": "end")
      end
      parts << tag.polygon(points: ([ "#{x.call(0)},#{base}" ] + views_line + [ "#{x.call(series.size - 1)},#{base}" ]).join(" "), class: "stats-views-area")
      parts << tag.polyline(points: views_line.join(" "), class: "stats-views-line")
      parts << tag.polyline(points: visitors_line.join(" "), class: "stats-visitors-line")
      series.each_with_index do |(time, visitors, views), i|
        parts << tag.text(label.call(time), x: x.call(i), y: CHART_HEIGHT - 8, class: "stats-axis", "text-anchor": "middle") if (i % every).zero?
        parts << tag.g(class: "stats-point") do
          tag.title(t("admin.stats.index.point", when: label.call(time), visitors: number_with_delimiter(visitors), views: number_with_delimiter(views))) +
            tag.rect(x: x.call(i) - [ step / 2, 4 ].max, y: CHART_PAD[:top], width: [ step, 8 ].max, height: plot_h, class: "stats-hit") +
            tag.circle(cx: x.call(i), cy: y.call(visitors), r: 3, class: "stats-visitors-dot")
        end
      end
      safe_join(parts)
    end
  end

  def stats_duration(seconds)
    seconds = seconds.to_i
    seconds < 60 ? t("admin.stats.index.seconds", count: seconds) : t("admin.stats.index.minutes", minutes: seconds / 60, seconds: seconds % 60)
  end

  # "+12%" against the previous period, green when better (lower is better for bounce rate).
  def stats_change(percent, lower_is_better: false)
    return tag.span("—", class: "stats-change") if percent.nil?
    good = lower_is_better ? percent <= 0 : percent >= 0
    tag.span("#{"+" if percent.positive?}#{percent}%", class: "stats-change #{good ? "is-up" : "is-down"}",
             title: t("admin.stats.index.vs_previous"))
  end

  private

  def nice_ceiling(value)
    magnitude = 10**Math.log10(value).floor
    [ 1, 2, 2.5, 5, 10 ].map { |m| (m * magnitude).ceil }.find { |v| v >= value && (v % 4).zero? } || (value / 4.0).ceil * 4
  end
end
