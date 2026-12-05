
# Repairs text damaged by the legacy database's SQL_ASCII storage:
# - double-encoded UTF-8 ("couldnâ€™t" -> "couldn’t"), reversible;
# - C1 control characters that stand for Windows-1252 punctuation (U+0092 -> "’");
# - replacement characters "�" the legacy system stored, repaired from context
#   ("Shelter�s" -> "Shelter’s", " � " -> " – ", quotes);
# - HTML entities in plain-text fields ("&amp;" -> "&").
module TextEncodingRepair
  # Characters that Windows-1252 can encode; runs of them may be double-encoded UTF-8.
  CP1252_RUN = /[Â-ô][\u0080-¿ŒœŠšŸŽžƒˆ˜–—‘-‚“-„†-•…‰‹›€™]+/
  C1 = /[\u0080-\u009F]/
  REPLACEMENT = "�"

  module_function

  def repair(text, html: false)
    return text if text.nil? || text.empty?
    fixed = text.dup
    # Text can be encoded more than twice (e.g. "MayorÂ’s"); repeat until stable.
    3.times do
      before = fixed
      fixed = fix_double_encoding(fixed)
      fixed = fixed.gsub(C1) { |char| [ char.ord ].pack("C").force_encoding("Windows-1252").encode("UTF-8", invalid: :replace, undef: :replace, replace: "") }
      break if fixed == before
    end
    fixed = html ? decode_html_entities(fixed) : decode_entities(fixed)
    fixed = fixed.gsub(/[\uF000-\uF0FF]/, "•") # Wingdings/Symbol bullets pasted from Word
    fixed = fix_replacement_characters(fixed) if fixed.include?(REPLACEMENT)
    fixed
  end

  def fix_double_encoding(text)
    text.gsub(CP1252_RUN) do |run|
      bytes = run.encode("Windows-1252").force_encoding("UTF-8")
      bytes.valid_encoding? && bytes != run ? bytes : run
    rescue Encoding::UndefinedConversionError
      run
    end
  end

  # The original characters are lost; restore only what context makes clear and
  # leave ambiguous ones (e.g. a lost accented letter) unchanged.
  def fix_replacement_characters(text)
    text = text.gsub(/(?<=\p{L})\uFFFD(?=(?:s|t|ll|re|ve|d|m)\b)/, "’") # Shelter’s, can’t
               .gsub(/(?<=\b\p{L})\uFFFD(?=\p{L})/, "’") # D’Rozario, O’Brien, l’eau
               .gsub(/(?<=\A|\n)([ \t]*)\uFFFD(?=[ \t])/) { "#{Regexp.last_match(1)}•" } # bullet at line start
               .gsub(/(?<=\s)\uFFFD(?=\s)/, "–") # spaced dash
    open_quote = false
    text.gsub(/(?<before>.?)\uFFFD(?=(?<after>.?))/m) do
      before = Regexp.last_match(:before)
      after = Regexp.last_match(:after)
      opening = (before.empty? || before.match?(/[\s(\[]/)) && after.match?(/\S/)
      closing = before.match?(/\S/) && (after.empty? || after.match?(/[\s.,;:!?)\]]/))
      if opening
        open_quote = true
        "#{before}“"
      elsif closing && open_quote
        open_quote = false
        "#{before}”"
      elsif closing && before == "s"
        "#{before}’" # plural possessive: Farmers’ Network
      else
        "#{before}#{REPLACEMENT}"
      end
    end
  end

  ENTITY = /&(?:#(\d{1,7})|#[xX](\h{1,6})|([a-zA-Z][a-zA-Z0-9]{1,31}));/
  # In HTML, characters that matter to markup stay escaped (in named form); every
  # other entity becomes the UTF-8 character itself.
  HTML_SPECIAL = { "<" => "&lt;", ">" => "&gt;", "&" => "&amp;", '"' => "&quot;", "'" => "&#39;" }.freeze

  # The character an entity stands for, "" for invalid code points, nil if unknown.
  def entity_char(decimal, hex, name)
    code = if decimal then decimal.to_i
    elsif hex then hex.to_i(16)
    elsif name == "nbsp" then 0x20
    else Nokogiri::HTML::NamedCharacters[name]
    end
    return nil if code.nil?
    return "" if code.zero? || code > 0x10FFFF || (0xD800..0xDFFF).cover?(code)
    [ code ].pack("U")
  end

  def decode_html_entities(text)
    text.gsub(ENTITY) do |entity|
      next entity if %w[&lt; &gt; &amp; &quot;].include?(entity)
      char = entity_char(Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3))
      char.nil? ? entity : HTML_SPECIAL.fetch(char, char)
    end
  end

  def decode_entities(text)
    text.gsub(ENTITY) { |entity| entity_char(Regexp.last_match(1), Regexp.last_match(2), Regexp.last_match(3)) || entity }
  end

  # [model, [columns], html?] processed by the repair task.
  TARGETS = [
    [ "Shelter", %w[name organization address town parish region state notes mission hours cat_notes info_source mgt_contact mgt_phone supply_contact
                     supply_phone other_contacts main_phone email website make_payable_to areas_served eligibility fee_explanation fee_is_for payment_forms
                     clients_must_bring temp_perm_explanation client_contact_name client_contact_address client_contact_phone client_contact_email
                     waiting_list_explanation], false ],
    [ "Condition", %w[notes packaged_as info_source], false ],
    [ "Item", %w[name notes], false ],
    [ "Category", %w[name notes], false ],
    [ "Campaign", %w[name description], false ],
    [ "CampaignMembership", %w[notes], false ],
    [ "History", %w[update_desc], true ]
  ].freeze

  def columns_for(model_name) = TARGETS.find { |name, *| name == model_name }&.dig(1) || []

  # Yields [model, id, column, before, after] for every value that changes.
  def each_change
    TARGETS.each do |model_name, columns, html|
      model = model_name.constantize
      columns = columns & model.column_names
      model.unscoped.select(:id, *columns).find_each(batch_size: 2000) do |record|
        columns.each do |column|
          before = record[column]
          next unless before.is_a?(String)
          after = repair(before, html: html)
          yield model, record.id, column, before, after if after != before
        end
      end
    end
  end
end
