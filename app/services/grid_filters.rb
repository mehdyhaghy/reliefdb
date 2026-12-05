# Translates AG Grid's filter model into bound SQL against a fixed column allowlist.
class GridFilters
  def self.clauses(raw, columns)
    model = JSON.parse(raw.to_s.presence || "{}")
    return [] unless model.is_a?(Hash)
    model.first(30).filter_map do |field, filter|
      next unless columns.include?(field) && filter.is_a?(Hash)
      clause(field.split.first, filter)
    end
  rescue JSON::ParserError
    []
  end

  def self.clause(field, filter, depth = 0)
    return if depth > 2
    if filter["conditions"].is_a?(Array)
      children = filter["conditions"].first(2).filter_map { |child| clause(field, child, depth + 1) if child.is_a?(Hash) }
      return if children.empty?
      join = filter["operator"] == "OR" ? " OR " : " AND "
      return [ children.map { |c| "(#{c.first})" }.join(join), *children.flat_map { |c| c.drop(1) } ]
    end
    if field == "categories.name"
      category_filter = filter.dup
      negative = %w[notEqual notContains].include?(filter["type"])
      category_filter["type"] = { "notEqual" => "equals", "notContains" => "contains" }.fetch(filter["type"], filter["type"])
      inner = clause("grid_category.name", category_filter, depth + 1)
      return unless inner
      return [ "#{negative ? 'NOT ' : ''}EXISTS (SELECT 1 FROM categories_items grid_membership JOIN categories grid_category ON grid_category.id = grid_membership.category_id WHERE grid_membership.item_id = conditions.item_id AND (#{inner.first}))", *inner.drop(1) ]
    end
    expression = "CAST(#{field} AS TEXT)"
    levels = case field
    when "shelters.status" then Shelter::Status.levels
    when "shelters.facility_type" then Shelter::FacilityType.levels
    when "conditions.urgency" then Need::Urgency.levels
    end
    if levels
      expression = "CASE #{field} " + levels.map { |id, label| "WHEN #{Integer(id)} THEN #{ActiveRecord::Base.connection.quote(label)}" }.join(" ") + " ELSE 'Unknown' END"
    end
    type = filter["type"]
    return [ "(#{expression} IS NULL OR #{expression} = '')" ] if type == "blank"
    return [ "(#{expression} IS NOT NULL AND #{expression} != '')" ] if type == "notBlank"
    if %w[conditions.qty_needed conditions.surplus_individual].include?(field)
      value = Float(filter["filter"], exception: false)
      return unless value&.finite?
      operator = { "equals" => "=", "notEqual" => "!=", "lessThan" => "<", "lessThanOrEqual" => "<=", "greaterThan" => ">", "greaterThanOrEqual" => ">=" }[type]
      return [ "CAST(#{field} AS NUMERIC) #{operator} ?", value ] if operator
      upper = Float(filter["filterTo"], exception: false)
      return [ "CAST(#{field} AS NUMERIC) BETWEEN ? AND ?", value, upper ] if type == "inRange" && upper&.finite?
      return
    end
    value = filter["filter"].to_s.first(500)
    escaped = ActiveRecord::Base.sanitize_sql_like(value)
    result = case type
    when "equals" then [ "LOWER(#{expression}) = LOWER(?)", value ]
    when "notEqual" then [ "LOWER(#{expression}) != LOWER(?)", value ]
    when "contains" then [ "LOWER(#{expression}) LIKE LOWER(?)", "%#{escaped}%" ]
    when "notContains" then [ "LOWER(#{expression}) NOT LIKE LOWER(?)", "%#{escaped}%" ]
    when "startsWith" then [ "LOWER(#{expression}) LIKE LOWER(?)", "#{escaped}%" ]
    when "endsWith" then [ "LOWER(#{expression}) LIKE LOWER(?)", "%#{escaped}" ]
    end
    # Countries are stored as codes; typing the name ("Nepal") finds them too.
    if result && field == "shelters.country" && %w[equals contains startsWith].include?(type) && (codes = Country.codes_named(value, match: type)).any?
      result = [ "(#{result.first} OR UPPER(#{field}) IN (?))", *result.drop(1), codes ]
    end
    result
  end
end
