# Adds a country column (ISO 3166-1 alpha-2, or "ALL" for worldwide) to facilities, and an
# archive status for facilities and items (hidden from the site until an admin brings them
# back). The legacy data kept the country in the state column: a US state code for US
# records, otherwise a mostly-ISO country code. This moves those codes to country.
class AddCountryAndArchive < ActiveRecord::Migration[8.1]
  # Legacy codes that are not the ISO code of the country they were used for.
  LEGACY_CODES = {
    "WW" => "ALL", "UK" => "GB", "DR" => "DO", "SP" => "ES", "I*" => "IN", "*C" => "CN",
    "CD" => "CA", # Canada (CA was taken by California)
    "IC" => "IS", # Iceland
    "IS" => "ID", # Indonesia (Gaza records are fixed below)
    "SL" => "LK", # Sri Lanka
    "TG" => "TO", # Tonga
    "GM" => "DE"  # Germany
  }.freeze
  # Continents rather than countries: kept in the region column.
  CONTINENTS = { "SA" => "South America", "EU" => "Europe" }.freeze
  US_STATES = %w[AL AK AZ AR CA CO CT DE DC FL GA HI ID IL IN IA KS KY LA ME MD MA MI MN MS MO MT NE NV NH NJ NM NY
                 NC ND OH OK OR PA RI SC SD TN TX UT VT VA WA WV WI WY PR VI GU AS MP].freeze
  ISO_CODES = %w[AF AX AL DZ AS AD AO AI AQ AG AR AM AW AU AT AZ BS BH BD BB BY BE BZ BJ BM BT BO BQ BA BW BV BR IO BN BG
                 BF BI CV KH CM CA KY CF TD CL CN CX CC CO KM CG CD CK CR CI HR CU CW CY CZ DK DJ DM DO EC EG SV GQ ER EE
                 SZ ET FK FO FJ FI FR GF PF TF GA GM GE DE GH GI GR GL GD GP GU GT GG GN GW GY HT HM VA HN HK HU IS IN ID
                 IR IQ IE IM IL IT JM JP JE JO KZ KE KI KP KR KW KG LA LV LB LS LR LY LI LT LU MO MG MW MY MV ML MT MH MQ
                 MR MU YT MX FM MD MC MN ME MS MA MZ MM NA NR NP NL NC NZ NI NE NG NU NF MK MP NO OM PK PW PS PA PG PY PE
                 PH PN PL PT PR QA RE RO RU RW BL SH KN LC MF PM VC WS SM ST SA SN RS SC SL SG SX SK SI SB SO ZA GS SS ES
                 LK SD SR SJ SE CH SY TW TJ TZ TH TL TG TK TO TT TN TR TM TC TV UG UA AE GB US UM UY UZ VU VE VN VG VI WF
                 EH YE ZM ZW].freeze

  def up
    add_column :shelters, :country, :string, limit: 3
    add_index :shelters, :country
    %i[shelters items].each do |table|
      add_column table, :archived_at, :datetime
      add_column table, :archived_by_id, :integer
      add_index table, :archived_at
    end

    execute "UPDATE shelters SET state = NULLIF(UPPER(TRIM(state)), '')"
    execute "UPDATE shelters SET country = 'US' WHERE state IN (#{quoted(US_STATES)})"
    # "US" in the state column meant a nationwide US record.
    execute "UPDATE shelters SET country = 'US', state = NULL WHERE state = 'US'"
    execute "UPDATE shelters SET country = 'PS', state = NULL WHERE state = 'IS' AND (name ILIKE '%gaza%' OR region ILIKE '%gaza%')"
    LEGACY_CODES.each do |legacy, iso|
      execute "UPDATE shelters SET country = #{quote(iso)}, state = NULL WHERE state = #{quote(legacy)}"
    end
    CONTINENTS.each do |legacy, region|
      execute "UPDATE shelters SET region = COALESCE(NULLIF(TRIM(region), ''), #{quote(region)}), state = NULL WHERE state = #{quote(legacy)}"
    end
    execute "UPDATE shelters SET country = state, state = NULL WHERE country IS NULL AND state IN (#{quoted(ISO_CODES - US_STATES)})"
  end

  # Country codes cannot be put back into the state column safely: ID, IN, DE and CA
  # would turn into US states. Restore from a backup instead.
  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  def quote(value) = connection.quote(value)

  def quoted(codes) = codes.map { |code| quote(code) }.join(", ")
end
