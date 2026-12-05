# After the staff addresses change in Admin › Settings, marks the past visits from them that are
# still in the access logs as staff (VisitorLogIngest#mark_staff_ips).
class MarkStaffVisitsJob < ApplicationJob
  queue_as :default

  def perform
    return 0 unless VisitorLogIngest.available?
    VisitorLogIngest.new.mark_staff_ips
  end
end
