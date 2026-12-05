# Undoes "Temporary" that the facility form chose by itself (bug bash 261020-003): until 2026-10-20 its
# "Temporary or permanent service?" list had no blank choice, so a facility created or edited with the
# field blank was saved as Temporary. A facility whose latest change to the field since SINCE was
# blank → Temporary, and which is still Temporary, goes back to blank (Unknown). Its updated date stays;
# the change is written to its history. Dry run unless apply: true.
class TempPermRepair
  # The new app went live on 2026-10-06; earlier history lines come from the old app.
  SINCE = Time.utc(2026, 10, 6)
  LABEL = "<b>Temp perm:</b> ".freeze
  DEFAULTED = "#{LABEL}(blank) → Temporary".freeze

  def initialize(apply: false, user: nil, since: SINCE)
    @apply = apply
    @user = user
    @since = since
  end

  # The facilities to change.
  def candidates
    histories = History.where(objtype: "Shelter").where("timestamp >= ?", @since)
                       .where("update_desc LIKE ?", "%#{LABEL}%").order(:timestamp, :id)
    latest = histories.each_with_object({}) do |history, last|
      line = history.update_desc.to_s.split("<br>").find { |part| part.start_with?(LABEL) }
      last[history.objid] = line if line
    end
    ids = latest.select { |_, line| line == DEFAULTED }.keys
    Shelter.where(id: ids, temp_perm: "Temporary").order(:id).to_a
  end

  def run
    raise ArgumentError, "a user is needed to record the facility history" if @apply && @user.nil?
    shelters = candidates
    return shelters unless @apply
    Shelter.transaction do
      shelters.each do |shelter|
        shelter.update_columns(temp_perm: nil)
        shelter.record_change("#{LABEL}Temporary → (blank) (the form had chosen Temporary by itself)", @user)
      end
    end
    shelters
  end
end
