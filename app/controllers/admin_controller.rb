class AdminController < ApplicationController
  rate_limit to: 5, within: 1.minute, only: :facilities_export, with: -> { head :too_many_requests }
  rate_limit to: 6, within: 10.minutes, only: :request_backup,
             with: -> { redirect_to admin_backups_path, alert: I18n.t("admin.flash.backup_rate_limited") }

  # Builds the Mailpit client; replaced in tests.
  class_attribute :mailpit_client_factory, default: -> { MailpitClient.new }

  def list
  end

  # Every facility as an Excel workbook, including closed and private records.
  def facilities_export
    data = FacilitySpreadsheet.new(facility_url: ->(shelter) { shelter_url(shelter) }).render
    send_data data, filename: "facilities-#{Date.current.iso8601}.xlsx",
                    type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
  end

  def backups
    catalog = BackupCatalog.new
    @backups = catalog.files
    @backup_status = catalog.status
    @heartbeat = Time.iso8601(@backup_status.fetch("heartbeat", "")) rescue nil
    @requests = BackupRequest.recent.includes(:requested_by).to_a
  end

  # Queues an immediate backup. The backups worker claims it from the database within
  # a minute; the web app never writes backup files or contacts the worker directly.
  def request_backup
    kind = params[:kind].to_s
    unless BackupRequest::KINDS.key?(kind)
      redirect_to admin_backups_path, alert: I18n.t("admin.flash.backup_unknown_kind")
      return
    end
    if BackupRequest.active.exists?(kind: kind)
      redirect_to admin_backups_path, notice: I18n.t("admin.flash.backup_already_queued.#{kind}")
      return
    end
    BackupRequest.create!(kind: kind, requested_by: current_user)
    redirect_to admin_backups_path, notice: I18n.t("admin.flash.backup_queued.#{kind}")
  end

  # Read-only view of mail caught by the bundled Mailpit test server.
  def mail
    @title = I18n.t("admin.mail.title")
    @messages = []
    client = mailpit_client_factory.call
    @messages = client.messages
    @message = client.message(params[:id]) if params[:id].present?
  rescue MailpitClient::Unavailable
    @unavailable = true
  end

  # The requested name is only compared with the backup directory's own listing;
  # the file sent is always a path from that listing, never one built from input.
  def download_backup
    requested = params[:filename].to_s
    backup = BackupCatalog.new.files.find { |file| file[:name] == requested }
    return head :not_found unless backup
    response.headers["Cache-Control"] = "no-store, private"
    send_file backup.fetch(:path), filename: backup.fetch(:name), type: "application/octet-stream", disposition: "attachment"
  end

  def data_quality
    @title = I18n.t("admin.data_quality.title")
    @report = DataQualityReport.new(data_quality_filters)
    @checks = @report.checks
  end

  def data_quality_check
    @report = DataQualityReport.new(data_quality_filters)
    @check = @report.check(params[:check]) or raise ActiveRecord::RecordNotFound
    raise ActiveRecord::RecordNotFound unless @check.kind == :facility
    @title = @check.title
    respond_to do |format|
      format.html do
        @page = [ params[:page].to_i, 1 ].max
        @total = @check.count
        @records = @check.scope.offset((@page - 1) * DataQualityReport::PER_PAGE).limit(DataQualityReport::PER_PAGE).to_a
        @missing = DataQualityReport.missing_by_id(@records.map(&:id))
      end
      format.csv do
        send_data data_quality_csv(@check), filename: "#{@check.key}-#{Date.current.iso8601}.csv", type: "text/csv"
      end
    end
  end

  def facility_colors
    @title = I18n.t("admin.facility_colors.title")
    @types = Shelter::FacilityType.selectable.sort
    @colors = Shelter::FacilityType.colors
    @defaults = Shelter::FacilityType.default_colors
    @icons = Shelter::FacilityType.icons
    @default_icons = Shelter::FacilityType::DEFAULT_ICONS
  end

  def update_facility_colors
    keys = Shelter::FacilityType.levels.keys.map(&:to_s)
    colors = params.fetch(:colors, {}).permit(keys).to_h
    icons = params.fetch(:icons, {}).permit(keys).to_h
    defaults = Shelter::FacilityType.default_colors
    default_icons = Shelter::FacilityType::DEFAULT_ICONS
    FacilityTypeColor.transaction do
      (colors.keys | icons.keys).each do |type|
        record = FacilityTypeColor.find_or_initialize_by(facility_type: Integer(type))
        # Only what differs from the default is stored; a type back on both defaults has no row.
        color = colors[type].to_s.strip
        color = nil if color.casecmp?(defaults[record.facility_type].to_s)
        icon = icons[type].to_s.strip
        icon = nil if icon == default_icons[record.facility_type]
        if params[:reset].present? || (color.blank? && icon.blank?)
          record.destroy! if record.persisted?
        else
          record.update!(color: color, icon: icon)
        end
      end
    end
    redirect_to facility_colors_admin_index_path, notice: I18n.t(params[:reset].present? ? "admin.flash.colors_reset" : "admin.flash.colors_saved")
  rescue ActiveRecord::RecordInvalid, ArgumentError
    redirect_to facility_colors_admin_index_path, alert: I18n.t("admin.flash.colors_invalid")
  end

  private

  def data_quality_filters
    params.permit(:state, :county, :status).to_h.transform_values { |value| value.to_s.strip.first(60) }
  end

  # Spreadsheet of a check's facilities (no private contact fields).
  def data_quality_csv(check)
    # Byte-order mark so spreadsheet apps read the file as UTF-8 (accents, quotes).
    "\uFEFF" + CSV.generate do |csv|
      csv << %w[id name organization type status address town county state zip main_phone website missing updated_at facility_url edit_url]
      check.scope.find_in_batches(batch_size: 500) do |batch|
        missing = DataQualityReport.missing_by_id(batch.map(&:id))
        batch.each do |s|
          csv << [ s.id, s.name, s.organization, Shelter::FacilityType.levels[s.read_attribute(:facility_type).to_i], Shelter::Status.levels[s.read_attribute(:status).to_i], s.address.to_s.squish, s.town, s.parish, s.state,
                   s.zip.presence, s.main_phone, s.website,
                   missing.fetch(s.id, []).join("; "), s.updated_at&.iso8601, shelter_url(s), edit_shelter_url(s) ]
        end
      end
    end
  end
end
