class Need < Condition
  class Urgency < LevelSetting
    include TranslatedLevels
    @levels = { 1 => "Very Urgent", 2 => "Urgent", 3 => "Average", 4 => "Not Urgent" }
  end

  def urgency
    Urgency.new(read_attribute("urgency"))
  end

  class CratePreference < LevelSetting
    include TranslatedLevels
    @levels = { 0 => "Unknown", 1 => "Individual Only", 2 => "Crates or Individual", 3 => "Prefer Crates", 4 => "Crates Only" }
  end

  def crate_preference
    CratePreference.new(read_attribute("crate_preference"))
  end

  class CanBuyLocal < LevelSetting
    include TranslatedLevels
    @levels = { 0 => "Unknown", 1 => "No", 2 => "Yes", 3=> "Difficult" }
  end

  def can_buy_local
    CanBuyLocal.new(read_attribute("can_buy_local"))
  end

  def qty
    begin
      qty_needed.to_i || 0
    rescue
      0
    end
  end
  def qty=(n)
    if qty_needed == nil and n == 0
      return 0
    end
    write_attribute("qty_needed", n)
  end
end
