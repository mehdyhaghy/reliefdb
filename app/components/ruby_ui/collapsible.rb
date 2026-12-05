# RubyUI Collapsible, adapted with lazy content loading for the item hierarchy.
# https://www.rubyui.com/docs/collapsible
module RubyUI
  class Collapsible < Base
    def initialize(open: false, **attrs)
      @open = open
      super(**attrs)
    end

    def view_template(&)
      div(**attrs, &)
    end

    private

    def default_attrs
      { data: { controller: "ruby-ui--collapsible", ruby_ui__collapsible_open_value: @open.to_s } }
    end
  end
end
