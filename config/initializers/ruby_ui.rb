# RubyUI manual component installation: https://www.rubyui.com/docs/installation/rails_importmaps
module RubyUI
  extend Phlex::Kit
end
Rails.autoloaders.main.inflector.inflect("ruby_ui" => "RubyUI")
Rails.autoloaders.main.push_dir(Rails.root.join("app/components/ruby_ui"), namespace: RubyUI)
