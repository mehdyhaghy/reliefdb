module RubyUI
  class CollapsibleContent < Base
    def view_template(&)
      div(**attrs, &)
    end

    private

    def default_attrs
      { data: { ruby_ui__collapsible_target: "content" } }
    end
  end
end
