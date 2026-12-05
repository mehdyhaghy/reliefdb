module UserHelper
  def user_label(key)
    I18n.t(key, scope: :user_ui, default: key.to_s.sub(/\Auser_/, "").sub(/_(button|form|link|head)\z/, "").humanize)
  end


  DEFAULT_HEAD_OPTIONS = {
    notice: true,
    message: true,
    error: false
  }.freeze unless const_defined? "DEFAULT_HEAD_OPTIONS"

  # Abstraction to make views a little cleaner
  def form_input(helper_method, field_name, options = {}, form_name = nil)
    form_name ||= "user"
    return hidden_field(form_name, field_name, options) if helper_method.to_s == "hidden_field"
    if helper_method.to_s.end_with?("button")
      return content_tag(:div, submit_tag(user_label(:"#{controller.controller_name}_#{field_name}_button"), options), class: "form-actions")
    end
    options = options.dup
    options[:id] ||= "#{form_name}_#{field_name}"
    options[:value] = "" if helper_method.to_s == "password_field"
    field = if helper_method.to_s == "select"
      select(form_name, field_name, options.delete("values"), options)
    else
      public_send(helper_method, form_name, field_name, options)
    end
    content_tag(:div, class: "form-field") do
      safe_join([ label_tag(options[:id], user_label(:"#{form_name}_#{field_name}_form")), field ])
    end
  end

  def button_helper(name, options = {})
    begin
      label = user_label(:"#{controller.controller_name}_#{name}_button")
    rescue
      label = name.to_s.titleize
    end
    submit_tag(label, options)
  end

  def link_helper(name, options = {})
    raise ArgumentError if name.nil?
    begin
      label = user_label(:"#{controller.controller_name}_#{name}_link")
    rescue
      label = name.to_s.titleize
    end
    link_to(label, options)
  end

  def title_helper
    "#{controller.controller_name.titleize} #{controller.action_name.titleize}"
  end

  def head_helper(options = {})
    begin
      label = user_label(:"#{controller.controller_name}_#{controller.action_name}_head")
    rescue
      label = "#{controller.controller_name.titleize} #{controller.action_name.titleize}"
    end
    notice = message = error = nil
    opts = DEFAULT_HEAD_OPTIONS.dup
    opts.update(options.symbolize_keys)
    s = "<h3>#{label}</h3>"
    if flash["notice"] and not opts[:notice].nil? and opts[:notice]
      notice = "<div><h3>#{flash['notice']}</h3></div>"
      s = s + notice
    end
    if flash["message"] and not opts[:message].nil? and opts[:message]
      message = "<div id=\"ErrorExplanation\"><p>#{flash['message']}</p></div>"
      s = s + message
    end
    if not opts[:error].nil? and opts[:error]
      if @user && @user.errors.any?
        error = "<div id='errorExplanation'>"
        error += "<h2>#{t("user_ui_errors.prohibited", count: @user.errors.count)}</h2>"
        error += "<ul>"
        @user.errors.full_messages.each do |message|
          error += "<li>#{message}</li>"
        end
        error += "</ul></div><br/>"
        s = s + error
      end
    end
   s.html_safe
  end

  def message_helper(name)
    user_label(:"#{controller.controller_name}_#{name}_message")
  end

  def start_form_tag_helper(options = {})
    url = url_for(action: "#{controller.action_name}")
    # Note: This helper should be replaced with modern form_with or form_tag blocks
    # For now, maintaining backwards compatibility
    form_tag(url, options)
  end

  def attributes(hash)
    hash.keys.inject("") { |attrs, key| attrs + %(#{key}="#{h(hash[key])}" ) }
  end

  def read_only_field(form_name, field_name, html_options)
    "<span #{attributes(html_options)}>#{instance_variable_get('@' + form_name)[field_name]}</span>".html_safe
  end

  def submit_button(form_name, prompt, html_options)
    %(<input name="submit" type="submit" value="#{prompt}" />).html_safe
  end

  def changeable(user, field)
    if user.new_record? or UserSystem::CONFIG[:changeable_fields].include?(field)
      :text_field
    else
      :read_only_field
    end
  end
end
