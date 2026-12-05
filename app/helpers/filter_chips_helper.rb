# Chips beside a list's count for its active column filters and search (shared/_filter_chips).
module FilterChipsHelper
  # [filter key, "State: MA"] for each column filter in the address, in column order.
  def grid_filter_chips(columns, names)
    model = JSON.parse(params[:grid_filters].to_s.presence || "{}") rescue {}
    return [] unless model.is_a?(Hash)
    columns.each_with_index.filter_map do |key, index|
      filter = model[key]
      next unless filter.is_a?(Hash) && (value = filter_chip_value(filter)).present?
      [ key, "#{names[index]}: #{value}" ]
    end
  end

  def filter_chip_value(filter, depth = 0)
    return if depth > 2
    if filter["conditions"].is_a?(Array)
      parts = filter["conditions"].first(2).filter_map { |child| filter_chip_value(child, depth + 1) if child.is_a?(Hash) }
      return parts.join(filter["operator"] == "OR" ? t("shared.filter_chips.or") : t("shared.filter_chips.and"))
    end
    value = filter["filter"].to_s.strip.truncate(40)
    case filter["type"]
    when "blank" then t("shared.filter_chips.blank")
    when "notBlank" then t("shared.filter_chips.not_blank")
    when "notEqual", "notContains" then t("shared.filter_chips.not", value: value) if value.present?
    when "startsWith" then "#{value}…" if value.present?
    when "endsWith" then "…#{value}" if value.present?
    when "lessThan" then "< #{value}" if value.present?
    when "lessThanOrEqual" then "≤ #{value}" if value.present?
    when "greaterThan" then "> #{value}" if value.present?
    when "greaterThanOrEqual" then "≥ #{value}" if value.present?
    when "inRange" then "#{value}–#{filter['filterTo']}" if value.present?
    else value.presence
    end
  end
end
