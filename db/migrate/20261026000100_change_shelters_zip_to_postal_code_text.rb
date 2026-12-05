# Postal codes as written locally ("02134", "SW1A 1AA", "01310-100"), not a number: the number lost
# US ZIPs' leading zeros and couldn't hold postal codes with letters or dashes. US ZIPs get their
# leading zeros back; other countries' numbers are kept as they were (Australia's 3004 is 4 digits).
class ChangeSheltersZipToPostalCodeText < ActiveRecord::Migration[8.1]
  def up
    change_column :shelters, :zip, :string, limit: 12,
                  using: "CASE WHEN zip > 0 THEN CASE WHEN country = 'US' AND zip <= 99999 THEN LPAD(zip::text, 5, '0') " \
                         "WHEN country = 'US' AND zip <= 999999999 THEN LPAD(zip::text, 9, '0') ELSE zip::text END END"
    execute "UPDATE shelters SET zip = LEFT(zip, 5) || '-' || RIGHT(zip, 4) WHERE country = 'US' AND zip ~ '^[0-9]{9}$'"
  end

  def down
    change_column :shelters, :zip, :integer,
                  using: "NULLIF(LEFT(REGEXP_REPLACE(COALESCE(zip, ''), '[^0-9]', '', 'g'), 9), '')::integer"
  end
end
