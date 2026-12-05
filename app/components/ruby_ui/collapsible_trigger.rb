module RubyUI
  class CollapsibleTrigger < Base
    def view_template(&)
      button(**attrs, &)
    end

    private

    def default_attrs
      { type: "button", data: { action: "click->ruby-ui--collapsible#toggle", ruby_ui__collapsible_target: "trigger" } }
    end
  end
end
