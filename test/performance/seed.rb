# Synthetic data for a disposable PostgreSQL database only.
abort "Set ALLOW_STRESS_SEED=1 on a database ending in _stress" unless
  ENV["ALLOW_STRESS_SEED"] == "1" &&
  ActiveRecord::Base.connection_db_config.database.end_with?("_stress")

connection = ActiveRecord::Base.connection
connection.execute(<<~SQL)
  INSERT INTO shelters (name, organization, state, parish, town, status, facility_type, created_at, updated_at)
  SELECT 'Stress facility ' || lpad(n::text, 5, '0'), 'Stress test',
    (ARRAY['TX','CA','LA','FL'])[1 + n % 4], 'County ' || (n % 50), 'City ' || (n % 100),
    1, 1, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
  FROM generate_series(1, 2000) n;

  INSERT INTO conditions (shelter_id, item_id, type, qty_needed, urgency, created_at, updated_at)
  SELECT s.id, i.id, 'Need', 10, 2, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP - (n || ' seconds')::interval
  FROM shelters s CROSS JOIN generate_series(1, 10) n
  CROSS JOIN LATERAL (SELECT id FROM items ORDER BY id LIMIT 1) i
  WHERE s.organization = 'Stress test';

  ANALYZE;
SQL
puts "Synthetic dataset: #{Shelter.count} shelters, #{Condition.count} conditions"
