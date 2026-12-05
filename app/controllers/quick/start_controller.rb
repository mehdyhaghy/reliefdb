class Quick::StartController < ApplicationController
  # Anyone can read the page; editing is for admins (see ApplicationController#protect?).
  before_action :require_admin, only: %i[edit update]

  def index
    @page = current_page
  end

  def edit
    @page = current_page
  end

  def update
    @page = params[:quick_start_edit].to_s
    if helpers.strip_tags(@page).strip.blank?
      flash.now[:alert] = t("quick.start.update.blank")
      render action: "edit", status: :unprocessable_content
    else
      setting = SiteSetting.instance
      setting.quick_start = @page
      setting.save!(validate: false)
      redirect_to action: "index"
    end
  end

  private

  # The saved text, or the page that ships with the app until an admin saves one.
  def current_page
    SiteSetting.current.quick_start.presence || File.read(Rails.root.join("app/views/quick/start/start.txt"))
  end

  def require_admin
    head :forbidden unless current_user&.priv_admin
  end
end
