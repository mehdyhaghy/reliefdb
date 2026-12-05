# ISO 3166-1 alpha-2 country codes with English names, plus "ALL" for records that
# serve the whole world (the legacy "WW" state code).
module Country
  WORLDWIDE = "ALL".freeze

  NAMES = {
    "AF" => "Afghanistan", "AX" => "Åland Islands", "AL" => "Albania", "DZ" => "Algeria", "AS" => "American Samoa",
    "AD" => "Andorra", "AO" => "Angola", "AI" => "Anguilla", "AQ" => "Antarctica", "AG" => "Antigua and Barbuda",
    "AR" => "Argentina", "AM" => "Armenia", "AW" => "Aruba", "AU" => "Australia", "AT" => "Austria",
    "AZ" => "Azerbaijan", "BS" => "Bahamas", "BH" => "Bahrain", "BD" => "Bangladesh", "BB" => "Barbados",
    "BY" => "Belarus", "BE" => "Belgium", "BZ" => "Belize", "BJ" => "Benin", "BM" => "Bermuda",
    "BT" => "Bhutan", "BO" => "Bolivia", "BQ" => "Bonaire, Sint Eustatius and Saba", "BA" => "Bosnia and Herzegovina",
    "BW" => "Botswana", "BV" => "Bouvet Island", "BR" => "Brazil", "IO" => "British Indian Ocean Territory",
    "BN" => "Brunei", "BG" => "Bulgaria", "BF" => "Burkina Faso", "BI" => "Burundi", "CV" => "Cabo Verde",
    "KH" => "Cambodia", "CM" => "Cameroon", "CA" => "Canada", "KY" => "Cayman Islands",
    "CF" => "Central African Republic", "TD" => "Chad", "CL" => "Chile", "CN" => "China", "CX" => "Christmas Island",
    "CC" => "Cocos (Keeling) Islands", "CO" => "Colombia", "KM" => "Comoros", "CG" => "Congo",
    "CD" => "Congo (Democratic Republic)", "CK" => "Cook Islands", "CR" => "Costa Rica", "CI" => "Côte d'Ivoire",
    "HR" => "Croatia", "CU" => "Cuba", "CW" => "Curaçao", "CY" => "Cyprus", "CZ" => "Czechia", "DK" => "Denmark",
    "DJ" => "Djibouti", "DM" => "Dominica", "DO" => "Dominican Republic", "EC" => "Ecuador", "EG" => "Egypt",
    "SV" => "El Salvador", "GQ" => "Equatorial Guinea", "ER" => "Eritrea", "EE" => "Estonia", "SZ" => "Eswatini",
    "ET" => "Ethiopia", "FK" => "Falkland Islands", "FO" => "Faroe Islands", "FJ" => "Fiji", "FI" => "Finland",
    "FR" => "France", "GF" => "French Guiana", "PF" => "French Polynesia", "TF" => "French Southern Territories",
    "GA" => "Gabon", "GM" => "Gambia", "GE" => "Georgia", "DE" => "Germany", "GH" => "Ghana", "GI" => "Gibraltar",
    "GR" => "Greece", "GL" => "Greenland", "GD" => "Grenada", "GP" => "Guadeloupe", "GU" => "Guam",
    "GT" => "Guatemala", "GG" => "Guernsey", "GN" => "Guinea", "GW" => "Guinea-Bissau", "GY" => "Guyana",
    "HT" => "Haiti", "HM" => "Heard Island and McDonald Islands", "VA" => "Holy See", "HN" => "Honduras",
    "HK" => "Hong Kong", "HU" => "Hungary", "IS" => "Iceland", "IN" => "India", "ID" => "Indonesia", "IR" => "Iran",
    "IQ" => "Iraq", "IE" => "Ireland", "IM" => "Isle of Man", "IL" => "Israel", "IT" => "Italy", "JM" => "Jamaica",
    "JP" => "Japan", "JE" => "Jersey", "JO" => "Jordan", "KZ" => "Kazakhstan", "KE" => "Kenya", "KI" => "Kiribati",
    "KP" => "North Korea", "KR" => "South Korea", "KW" => "Kuwait", "KG" => "Kyrgyzstan", "LA" => "Laos",
    "LV" => "Latvia", "LB" => "Lebanon", "LS" => "Lesotho", "LR" => "Liberia", "LY" => "Libya",
    "LI" => "Liechtenstein", "LT" => "Lithuania", "LU" => "Luxembourg", "MO" => "Macao", "MG" => "Madagascar",
    "MW" => "Malawi", "MY" => "Malaysia", "MV" => "Maldives", "ML" => "Mali", "MT" => "Malta",
    "MH" => "Marshall Islands", "MQ" => "Martinique", "MR" => "Mauritania", "MU" => "Mauritius", "YT" => "Mayotte",
    "MX" => "Mexico", "FM" => "Micronesia", "MD" => "Moldova", "MC" => "Monaco", "MN" => "Mongolia",
    "ME" => "Montenegro", "MS" => "Montserrat", "MA" => "Morocco", "MZ" => "Mozambique", "MM" => "Myanmar",
    "NA" => "Namibia", "NR" => "Nauru", "NP" => "Nepal", "NL" => "Netherlands", "NC" => "New Caledonia",
    "NZ" => "New Zealand", "NI" => "Nicaragua", "NE" => "Niger", "NG" => "Nigeria", "NU" => "Niue",
    "NF" => "Norfolk Island", "MK" => "North Macedonia", "MP" => "Northern Mariana Islands", "NO" => "Norway",
    "OM" => "Oman", "PK" => "Pakistan", "PW" => "Palau", "PS" => "Palestine", "PA" => "Panama",
    "PG" => "Papua New Guinea", "PY" => "Paraguay", "PE" => "Peru", "PH" => "Philippines", "PN" => "Pitcairn",
    "PL" => "Poland", "PT" => "Portugal", "PR" => "Puerto Rico", "QA" => "Qatar", "RE" => "Réunion",
    "RO" => "Romania", "RU" => "Russia", "RW" => "Rwanda", "BL" => "Saint Barthélemy", "SH" => "Saint Helena",
    "KN" => "Saint Kitts and Nevis", "LC" => "Saint Lucia", "MF" => "Saint Martin", "PM" => "Saint Pierre and Miquelon",
    "VC" => "Saint Vincent and the Grenadines", "WS" => "Samoa", "SM" => "San Marino", "ST" => "São Tomé and Príncipe",
    "SA" => "Saudi Arabia", "SN" => "Senegal", "RS" => "Serbia", "SC" => "Seychelles", "SL" => "Sierra Leone",
    "SG" => "Singapore", "SX" => "Sint Maarten", "SK" => "Slovakia", "SI" => "Slovenia", "SB" => "Solomon Islands",
    "SO" => "Somalia", "ZA" => "South Africa", "GS" => "South Georgia and the South Sandwich Islands",
    "SS" => "South Sudan", "ES" => "Spain", "LK" => "Sri Lanka", "SD" => "Sudan", "SR" => "Suriname",
    "SJ" => "Svalbard and Jan Mayen", "SE" => "Sweden", "CH" => "Switzerland", "SY" => "Syria", "TW" => "Taiwan",
    "TJ" => "Tajikistan", "TZ" => "Tanzania", "TH" => "Thailand", "TL" => "Timor-Leste", "TG" => "Togo",
    "TK" => "Tokelau", "TO" => "Tonga", "TT" => "Trinidad and Tobago", "TN" => "Tunisia", "TR" => "Turkey",
    "TM" => "Turkmenistan", "TC" => "Turks and Caicos Islands", "TV" => "Tuvalu", "UG" => "Uganda", "UA" => "Ukraine",
    "AE" => "United Arab Emirates", "GB" => "United Kingdom", "US" => "United States",
    "UM" => "United States Minor Outlying Islands", "UY" => "Uruguay", "UZ" => "Uzbekistan", "VU" => "Vanuatu",
    "VE" => "Venezuela", "VN" => "Vietnam", "VG" => "Virgin Islands (British)", "VI" => "Virgin Islands (U.S.)",
    "WF" => "Wallis and Futuna", "EH" => "Western Sahara", "YE" => "Yemen", "ZM" => "Zambia", "ZW" => "Zimbabwe"
  }.freeze

  US_STATES = %w[AL AK AZ AR CA CO CT DE DC FL GA HI ID IL IN IA KS KY LA ME MD MA MI MN MS MO MT NE NV NH NJ NM NY
                 NC ND OH OK OR PA RI SC SD TN TX UT VT VA WA WV WI WY].freeze
  # US territories that also have a postal state code.
  US_TERRITORIES = %w[PR VI GU AS MP].freeze
  # Full names for map lookups: OpenStreetMap reads "LA" as Los Angeles and "WA" as Washington, DC.
  US_STATE_NAMES = {
    "AL" => "Alabama", "AK" => "Alaska", "AZ" => "Arizona", "AR" => "Arkansas", "CA" => "California", "CO" => "Colorado",
    "CT" => "Connecticut", "DE" => "Delaware", "DC" => "District of Columbia", "FL" => "Florida", "GA" => "Georgia",
    "HI" => "Hawaii", "ID" => "Idaho", "IL" => "Illinois", "IN" => "Indiana", "IA" => "Iowa", "KS" => "Kansas",
    "KY" => "Kentucky", "LA" => "Louisiana", "ME" => "Maine", "MD" => "Maryland", "MA" => "Massachusetts",
    "MI" => "Michigan", "MN" => "Minnesota", "MS" => "Mississippi", "MO" => "Missouri", "MT" => "Montana",
    "NE" => "Nebraska", "NV" => "Nevada", "NH" => "New Hampshire", "NJ" => "New Jersey", "NM" => "New Mexico",
    "NY" => "New York", "NC" => "North Carolina", "ND" => "North Dakota", "OH" => "Ohio", "OK" => "Oklahoma",
    "OR" => "Oregon", "PA" => "Pennsylvania", "RI" => "Rhode Island", "SC" => "South Carolina", "SD" => "South Dakota",
    "TN" => "Tennessee", "TX" => "Texas", "UT" => "Utah", "VT" => "Vermont", "VA" => "Virginia", "WA" => "Washington",
    "WV" => "West Virginia", "WI" => "Wisconsin", "WY" => "Wyoming", "PR" => "Puerto Rico",
    "VI" => "United States Virgin Islands", "GU" => "Guam", "AS" => "American Samoa", "MP" => "Northern Mariana Islands"
  }.freeze

  # Countries by continent, for searches by continent name (bug bash 261124-002). Only Africa, Asia
  # and Europe; Russia, Turkey and Cyprus count in both Asia and Europe.
  CONTINENTS = {
    "Africa" => %w[DZ AO BJ BW BF BI CV CM CF TD KM CG CD CI DJ EG GQ ER SZ ET GA GM GH GN GW KE LS LR LY MG MW ML
                   MR MU YT MA MZ NA NE NG RE RW SH ST SN SC SL SO ZA SS SD TZ TG TN UG EH ZM ZW IO],
    "Asia" => %w[AF AM AZ BH BD BT BN KH CN CY GE HK IN ID IR IQ IL JP JO KZ KP KR KW KG LA LB MO MY MV MN MM NP OM PK
                 PS PH QA RU SA SG LK SY TW TJ TH TL TR TM AE UZ VN YE],
    "Europe" => %w[AX AL AD AT BY BE BA BG HR CY CZ DK EE FO FI FR DE GI GR GG VA HU IS IE IM IT JE LV LI LT LU MT MD MC
                   ME NL MK NO PL PT RO RU SM RS SK SI ES SJ SE CH TR UA GB]
  }.freeze

  # Codes of the countries on the continents whose name starts with a typed word ("afr", "europ").
  def self.codes_on_continent(word)
    word = word.to_s.strip.downcase
    return [] if word.size < 3
    CONTINENTS.select { |name, _| name.downcase.start_with?(word) }.values.flatten.uniq
  end

  # Codes of the countries whose English name matches typed text ("Nepal" -> NP), for searches by name.
  def self.codes_named(text, match: "equals")
    text = ActiveSupport::Inflector.transliterate(text.to_s.strip).downcase
    return [] if text.size < 3
    NAMES.select do |_, name|
      name = ActiveSupport::Inflector.transliterate(name).downcase
      case match
      when "contains" then name.include?(text)
      when "startsWith" then name.start_with?(text)
      else name == text
      end
    end.keys
  end

  def self.name_for(code)
    code = code.to_s.upcase
    code == WORLDWIDE ? I18n.t("countries.worldwide", default: "Worldwide") : NAMES.fetch(code, code.presence)
  end

  def self.valid?(code)
    code == WORLDWIDE || NAMES.key?(code)
  end

  # Flag emoji built from the code's letters (regional indicator symbols); a globe for worldwide.
  def self.flag(code)
    code = code.to_s.upcase
    return "\u{1F310}" if code == WORLDWIDE
    code.match?(/\A[A-Z]{2}\z/) ? code.chars.map { |char| (0x1F1E6 + char.ord - 65).chr(Encoding::UTF_8) }.join : ""
  end

  # Select options: ["name flag", code, { data-name }] (name first so typing a letter jumps
  # to it); United States first, then worldwide,
  # then the rest by name. data-name holds the plain name for place lookups.
  def self.options
    codes = [ "US", WORLDWIDE ] + NAMES.except("US").sort_by { |_, name| ActiveSupport::Inflector.transliterate(name) }.map(&:first)
    codes.map { |code| [ "#{name_for(code)} #{flag(code)}", code, { "data-name" => name_for(code) } ] }
  end
end
