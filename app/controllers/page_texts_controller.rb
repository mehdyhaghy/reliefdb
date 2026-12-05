# Admins rewrite the Help page's sections and the list guides in the site's editor, in the
# page's language; "Back to the original text" removes theirs (bug bash 261019-004).
class PageTextsController < ApplicationController
  before_action :require_admin
  before_action { @key = params[:id].to_s.presence_in(PageText::PAGES.keys) or raise ActiveRecord::RecordNotFound }

  def edit
    @title = t(".title")
    @saved = PageText.find_by(key: @key, locale: I18n.locale.to_s)
    # A plain string, so the page escapes it into the editor's value.
    @body = @saved&.body || render_to_string(partial: "about/texts/#{@key}", formats: [ :html ]).to_str
  end

  def update
    @body = params[:page_text_body].to_s
    if helpers.strip_tags(@body).strip.blank?
      @title = t("page_texts.edit.title")
      @saved = PageText.find_by(key: @key, locale: I18n.locale.to_s)
      flash.now[:alert] = t(".blank")
      return render :edit, status: :unprocessable_content
    end
    PageText.find_or_initialize_by(key: @key, locale: I18n.locale.to_s).update!(body: @body, updated_by_id: current_user.id)
    redirect_to PageText::PAGES.fetch(@key), notice: t(".saved")
  end

  def destroy
    PageText.where(key: @key, locale: I18n.locale.to_s).delete_all
    redirect_to PageText::PAGES.fetch(@key), notice: t(".restored")
  end

  private

  def require_admin
    head :forbidden unless current_user&.priv_admin
  end
end
