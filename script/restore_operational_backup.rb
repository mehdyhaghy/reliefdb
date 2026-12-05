# Run with Rails runner against a local development database only.
# Input is a pg_restore --data-only extraction containing the allowlisted tables.
abort "Development only" unless Rails.env.development?
require "digest"
ActiveRecord::Base.logger = nil
tables = %w[categories categories_items conditions faq_categories faq_entries items loads resources resources_shelters shelters]
# Tables added by the new application; restored when the backup has them (legacy dumps do not).
optional = %w[campaigns campaign_memberships site_settings facility_type_colors]
connection = ActiveRecord::Base.connection
pg = connection.raw_connection
quote = ->(name) { connection.quote_column_name(name) }
users_before = Digest::SHA256.hexdigest(connection.select_all("SELECT * FROM users ORDER BY id").to_json)
blocks = {}
File.open(ARGV.fetch(0), "rb") do |file|
  while (line = file.gets)
    next unless (match = line.match(/\ACOPY public\.(\w+) \((.+)\) FROM stdin;/))
    table = match[1]
    next unless (tables + optional).include?(table)
    columns = match[2].split(", ").map { |col| col.delete('"') }
    rows = []
    while (row = file.gets) && row != "\\.\n"
      rows << row.split("\t", -1).map { |value| value.force_encoding("UTF-8").valid_encoding? ? value : value.force_encoding("Windows-1252").encode("UTF-8", invalid: :replace, undef: :replace) }.join("\t")
    end
    blocks[table] = [ columns, rows ]
  end
end
abort "Missing operational tables: #{(tables - blocks.keys).join(', ')}" unless (tables - blocks.keys).empty?
tables += optional.select { |table| blocks.key?(table) }
connection.transaction do
  blocks.each do |table, (columns, rows)|
    stage = "restore_#{table}"
    connection.execute("CREATE TEMP TABLE #{quote.call(stage)} (#{columns.map { |col| "#{quote.call(col)} text" }.join(', ')}) ON COMMIT DROP")
    pg.copy_data("COPY #{quote.call(stage)} FROM STDIN") { rows.each { |row| pg.put_copy_data(row) } }
  end
  # The legacy database had no condition primary key and contains one duplicate ID.
  # Keep both records; no restored table references a condition ID.
  remapped = connection.select_value("SELECT count(*) - count(DISTINCT id) FROM restore_conditions").to_i
  connection.execute(<<~SQL)
    WITH ranked AS (SELECT ctid, id, row_number() OVER (PARTITION BY id ORDER BY ctid) AS occurrence FROM restore_conditions),
    duplicates AS (SELECT ctid, row_number() OVER (ORDER BY id::bigint, ctid) AS offset FROM ranked WHERE occurrence > 1),
    maximum AS (SELECT max(id::bigint) AS id FROM restore_conditions)
    UPDATE restore_conditions AS target SET id = (maximum.id + duplicates.offset)::text
    FROM duplicates, maximum WHERE target.ctid = duplicates.ctid
  SQL
  puts "Condition IDs reassigned to preserve duplicate records: #{remapped}"
  # Remove sample associations/history so old local IDs cannot attach to restored entities.
  %w[shelters_users histories searches].each { |table| connection.execute("DELETE FROM #{quote.call(table)}") }
  tables.reverse_each { |table| connection.execute("DELETE FROM #{quote.call(table)}") }
  tables.each do |table|
    source_columns = blocks.fetch(table).first
    columns = connection.columns(table).select { |col| source_columns.include?(col.name) }
    expressions = columns.map do |col|
      if %w[updated_by_id cond_updated_by_id].include?(col.name)
        # No production identity is imported or attached to a coincidentally matching local ID.
        col.null ? "NULL" : "#{Integer(User.order(:id).pick(:id))}"
      else
        "#{quote.call(col.name)}::#{col.sql_type}"
      end
    end
    connection.execute("INSERT INTO #{quote.call(table)} (#{columns.map { |col| quote.call(col.name) }.join(', ')}) SELECT #{expressions.join(', ')} FROM #{quote.call("restore_#{table}")}")
    connection.reset_pk_sequence!(table) if columns.any? { |col| col.name == "id" }
  end
  checks = {
    condition_items: "SELECT count(*) FROM conditions c LEFT JOIN items i ON i.id=c.item_id WHERE i.id IS NULL",
    condition_facilities: "SELECT count(*) FROM conditions c LEFT JOIN shelters s ON s.id=c.shelter_id WHERE s.id IS NULL",
    category_items: "SELECT count(*) FROM categories_items ci LEFT JOIN categories c ON c.id=ci.category_id LEFT JOIN items i ON i.id=ci.item_id WHERE c.id IS NULL OR i.id IS NULL"
  }
  checks.each { |name, sql| abort "Broken relationship: #{name}" unless connection.select_value(sql).to_i.zero? }
  abort "Local users changed" unless users_before == Digest::SHA256.hexdigest(connection.select_all("SELECT * FROM users ORDER BY id").to_json)
end
puts JSON.pretty_generate(tables.to_h { |table| [ table, connection.select_value("SELECT count(*) FROM #{quote.call(table)}") ] }.merge(local_users_unchanged: true))
