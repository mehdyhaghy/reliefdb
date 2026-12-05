# One-time import of the legacy production database into a fresh deployment.
# Usage: CONFIRM_LEGACY_IMPORT=1 bin/rails runner script/import_legacy_production.rb legacy-data.sql
# Input is `pg_restore --data-only --no-owner -f legacy-data.sql legacy.dump` (COPY format).
# Unlike script/restore_operational_backup.rb, this keeps users, their IDs, legacy password
# hashes, facility memberships, and history. It refuses to run if the target has any account
# other than the sample ones db:prepare may have seeded; those sample rows are replaced.
abort "Set CONFIRM_LEGACY_IMPORT=1" unless ENV["CONFIRM_LEGACY_IMPORT"] == "1"
ActiveRecord::Base.logger = nil
required = %w[categories categories_items conditions items shelters users]
optional = %w[faq_categories faq_entries histories loads projects resources resources_shelters searches shelters_users tasks]
connection = ActiveRecord::Base.connection
pg = connection.raw_connection
quote = ->(name) { connection.quote_column_name(name) }
abort "Target database already has real accounts" if User.where.not(login: %w[admin testuser]).exists?
blocks = {}
skipped = []
File.open(ARGV.fetch(0), "rb") do |file|
  while (line = file.gets)
    next unless (match = line.match(/\ACOPY public\.(\w+) \((.+)\) FROM stdin;/))
    table = match[1]
    columns = match[2].split(", ").map { |col| col.delete('"') }
    rows = []
    while (row = file.gets) && row != "\\.\n"
      rows << row.split("\t", -1).map { |value| value.force_encoding("UTF-8").valid_encoding? ? value : value.force_encoding("Windows-1252").encode("UTF-8", invalid: :replace, undef: :replace) }.join("\t")
    end
    if (required + optional).include?(table)
      blocks[table] = [ columns, rows ]
    else
      skipped << table
    end
  end
end
missing = required - blocks.keys
abort "Missing required tables: #{missing.join(', ')}" if missing.any?
tables = (required + optional) & blocks.keys
connection.transaction do
  blocks.each do |table, (columns, rows)|
    stage = "restore_#{table}"
    connection.execute("CREATE TEMP TABLE #{quote.call(stage)} (#{columns.map { |col| "#{quote.call(col)} text" }.join(', ')}) ON COMMIT DROP")
    pg.copy_data("COPY #{quote.call(stage)} FROM STDIN") { rows.each { |row| pg.put_copy_data(row) } }
  end
  # The legacy database had no condition primary key and contains duplicate IDs.
  # Keep every record; no restored table references a condition ID.
  remapped = connection.select_value("SELECT count(*) - count(DISTINCT id) FROM restore_conditions").to_i
  connection.execute(<<~SQL)
    WITH ranked AS (SELECT ctid, id, row_number() OVER (PARTITION BY id ORDER BY ctid) AS occurrence FROM restore_conditions),
    duplicates AS (SELECT ctid, row_number() OVER (ORDER BY id::bigint, ctid) AS offset FROM ranked WHERE occurrence > 1),
    maximum AS (SELECT max(id::bigint) AS id FROM restore_conditions)
    UPDATE restore_conditions AS target SET id = (maximum.id + duplicates.offset)::text
    FROM duplicates, maximum WHERE target.ctid = duplicates.ctid
  SQL
  # Remove any rows created by db:prepare so only legacy data remains.
  (tables | %w[shelters_users histories searches]).reverse_each { |table| connection.execute("DELETE FROM #{quote.call(table)}") }
  tables.each do |table|
    source_columns = blocks.fetch(table).first
    columns = connection.columns(table).select { |col| source_columns.include?(col.name) }
    expressions = columns.map { |col| "#{quote.call(col.name)}::#{col.sql_type}" }
    connection.execute("INSERT INTO #{quote.call(table)} (#{columns.map { |col| quote.call(col.name) }.join(', ')}) SELECT #{expressions.join(', ')} FROM #{quote.call("restore_#{table}")}")
    connection.reset_pk_sequence!(table) if columns.any? { |col| col.name == "id" }
  end
  checks = {
    condition_items: "SELECT count(*) FROM conditions c LEFT JOIN items i ON i.id=c.item_id WHERE i.id IS NULL",
    condition_facilities: "SELECT count(*) FROM conditions c LEFT JOIN shelters s ON s.id=c.shelter_id WHERE s.id IS NULL",
    category_items: "SELECT count(*) FROM categories_items ci LEFT JOIN categories c ON c.id=ci.category_id LEFT JOIN items i ON i.id=ci.item_id WHERE c.id IS NULL OR i.id IS NULL"
  }
  checks.each { |name, sql| abort "Broken relationship: #{name}" unless connection.select_value(sql).to_i.zero? }
  puts "Condition IDs reassigned to preserve duplicate records: #{remapped}"
end
puts "Skipped legacy tables: #{skipped.join(', ')}" if skipped.any?
puts JSON.pretty_generate(tables.to_h { |table| [ table, connection.select_value("SELECT count(*) FROM #{quote.call(table)}") ] })
