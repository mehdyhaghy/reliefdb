class AboutController < ApplicationController
  # Bots fill the hidden field or post within seconds of loading the form; people don't.
  MIN_FORM_SECONDS = 3
  rate_limit to: 5, within: 10.minutes, only: %i[suggest feedback],
             with: -> { redirect_to contact_about_index_path(anchor: action_name), alert: t("about.suggest.too_many") }

  def index
  end

  def contact
    @suggestion = OrgSuggestion.new
    # "Suggest a change" links prefill the message (?message=), e.g. from the 403 page.
    @feedback = OrgSuggestion.new(kind: "feedback", details: params[:message].is_a?(String) ? params[:message].first(2000) : nil)
    new_challenge
  end

  # "Know an organization we're missing?" on the Contact page (bug bash 261011-74).
  def suggest
    @suggestion = OrgSuggestion.new(params.fetch(:org_suggestion, {}).permit(:name, :place, :website, :details, :contact))
    save_from_contact(@suggestion, "suggest")
  end

  # "Send us feedback" on the Contact page, read in Admin › Suggestions with the suggestions.
  def feedback
    @feedback = OrgSuggestion.new(params.fetch(:feedback, {}).permit(:details, :contact).merge(kind: "feedback"))
    save_from_contact(@feedback, "feedback")
  end

  def help
    case params[:id]
    when "facility"
        render "about/helpfaclist"
    when "search"
        @helpreturn = %w[facilities conditions].include?(params[:helpreturn]) ? params[:helpreturn] : "facilities"
        render "about/helpsearch"
    when "conditions"
        render "about/helpcondlist"
    else
        render "help"
    end
  end

  def faq
  end

  def donate
  end

  # Lists the site's cookies and lets visitors change their choice (bug bash 261016-018).
  def cookie_policy
    @title = t("about.cookie_policy.title")
  end

  # The cookie banner's and the Cookies page's Accept / Reject. Works without JavaScript.
  def cookie_choice
    choice = params[:choice] == "accept" ? "accepted" : "rejected"
    cookies[CONSENT_COOKIE] = { value: choice, expires: 1.year, same_site: :lax }
    # The language cookie is set again, kept a year or only for this visit to match the choice.
    remember_locale(cookies[LOCALE_COOKIE]) if cookies[LOCALE_COOKIE].present?
    redirect_to safe_return_path(params[:return_to]) || cookie_policy_path, notice: t("about.cookie_policy.saved")
  end

  private

  def save_from_contact(record, anchor)
    return redirect_to(contact_about_index_path(anchor: anchor), notice: t("about.#{anchor}.thanks")) if likely_bot?
    # A small sum keeps simple bots out; a wrong answer gets a new question, the fields stay filled.
    record.errors.add(:base, t("about.suggest.wrong_answer")) unless params[:answer].to_s.strip == form_stamp["sum"].to_s
    if record.errors.none? && record.save
      redirect_to contact_about_index_path(anchor: anchor), notice: t("about.#{anchor}.thanks")
    else
      @suggestion ||= OrgSuggestion.new
      @feedback ||= OrgSuggestion.new(kind: "feedback")
      @failed_form = anchor
      new_challenge
      render :contact, status: :unprocessable_entity
    end
  end

  # The form carries when it was shown and the answer to its sum, signed so it can't be changed.
  def new_challenge
    numbers = [ rand(1..9), rand(1..9) ]
    @challenge = numbers.join(" + ")
    @stamp = form_stamps.generate({ "time" => Time.current.to_i, "sum" => numbers.sum }, expires_in: 1.day)
  end

  def form_stamp
    @form_stamp ||= form_stamps.verified(params[:stamp].to_s).then { |value| value.is_a?(Hash) ? value : {} }
  end

  def likely_bot?
    started = form_stamp["time"]
    params[:nickname].present? || !started.is_a?(Integer) || Time.current.to_i - started < MIN_FORM_SECONDS
  end

  def form_stamps = Rails.application.message_verifier(:org_suggestion_form)
end
