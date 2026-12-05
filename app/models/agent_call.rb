# Daily counts of calls from agents and other programs: the public JSON API ("api") and the MCP
# endpoint ("mcp"), per tool and client, with errors and total time. Shown in Admin › Activity.
# Only a client name is stored (the MCP client's own name, else the first word of its User-Agent),
# never an address, so a scanner can't fill the table: past CLIENTS_PER_DAY names a day, new ones
# count as "other".
class AgentCall < ApplicationRecord
  CHANNELS = %w[api mcp].freeze
  RATE_LIMITED = "rate_limited".freeze
  CLIENTS_PER_DAY = 50
  OTHER = "other".freeze

  def self.record(channel:, tool:, client:, ms: 0, error: false, day: Time.current.to_date)
    client = OTHER unless where(day:, channel:, client:).exists? ||
                          where(day:, channel:).distinct.count(:client) < CLIENTS_PER_DAY
    upsert({ day:, channel:, tool: tool.to_s.first(40), client:, calls: 1, errors_count: error ? 1 : 0, total_ms: ms.to_i },
           unique_by: %i[day channel tool client],
           on_duplicate: Arel.sql("calls = agent_calls.calls + 1, errors_count = agent_calls.errors_count + EXCLUDED.errors_count, " \
                                  "total_ms = agent_calls.total_ms + EXCLUDED.total_ms"))
  rescue ActiveRecord::ActiveRecordError => e
    Rails.logger.warn("Agent call not recorded: #{e.message}")
  end

  # "claude-ai", "python-httpx" ...: lowercase letters, digits, dot, dash and underscore only.
  def self.client_from(name)
    name.to_s.downcase[/\A[a-z0-9][a-z0-9._-]{0,39}/] || "unknown"
  end

  # [[channel, tool, calls, errors, average ms]] for the last `days` days, busiest first.
  def self.by_tool(days: 30, today: Time.current.to_date)
    where(day: (today - (days - 1))..today).group(:channel, :tool)
      .pluck(:channel, :tool, Arel.sql("SUM(calls)"), Arel.sql("SUM(errors_count)"), Arel.sql("SUM(total_ms)"))
      .map { |channel, tool, calls, errors, ms| [ channel, tool, calls, errors, calls.positive? ? (ms / calls).round : 0 ] }
      .sort_by { |row| -row[2] }
  end

  # [[client, calls]] for the last `days` days, busiest first.
  def self.top_clients(days: 30, limit: 10, today: Time.current.to_date)
    where(day: (today - (days - 1))..today).group(:client).order(Arel.sql("SUM(calls) DESC")).limit(limit).sum(:calls).to_a
  end
end
