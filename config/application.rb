require_relative "boot"
require_relative "../lib/drain_check"
require_relative "../lib/canonical_host"
require_relative "../lib/browser_check"

require "rails"
# Only the frameworks the application uses (no Active Storage, Action Cable,
# Action Text or Action Mailbox).
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"
require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Reliefdb
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Bound regular expression matching time (guards against ReDoS).
    Regexp.timeout = 1

    # Production mounts the master key as a file; read it directly so commands run via
    # `docker compose exec` (which skips the entrypoint) can decrypt credentials too.
    if ENV["RAILS_MASTER_KEY"].blank? && ENV["RAILS_MASTER_KEY_FILE"].present? && File.readable?(ENV["RAILS_MASTER_KEY_FILE"])
      config.credentials.key_path = ENV["RAILS_MASTER_KEY_FILE"]
    end

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks browser_check.rb canonical_host.rb drain_check.rb timestamped_log_formatter.rb])

    # /up answers 503 while a deploy drains this container; X-Runtime is not sent, so
    # responses do not reveal server timing.
    config.middleware.insert_before 0, DrainCheck
    config.middleware.delete Rack::Runtime

    # Filtered map and list page loads need a cookie set by JavaScript (lib/browser_check.rb);
    # after RemoteIp so it sees the visitor's address, before sessions and the database.
    config.middleware.insert_after ActionDispatch::RemoteIp, BrowserCheck

    # Behind Cloudflare the visitor is the right-most X-Forwarded-For address that is neither
    # private (Pingap) nor Cloudflare's (config/cloudflare_ips.txt).
    config.action_dispatch.trusted_proxies = ActionDispatch::RemoteIp::TRUSTED_PROXIES +
      Rails.root.join("config/cloudflare_ips.txt").readlines(chomp: true).reject { |line| line.empty? || line.start_with?("#") }.map { |range| IPAddr.new(range) }

    # Interface languages (footer picker); add one only when there are active facilities in
    # places that speak it. Only interface text is translated; what people
    # enter (facility names, notes, items, FAQ answers) is shown as entered.
    config.i18n.available_locales = [ :en, :es, :fr, :"pt-BR" ]
    config.i18n.default_locale = :en
    config.i18n.fallbacks = [ :en ]
    config.i18n.load_path += Dir[Rails.root.join("config/locales/**/*.yml")]

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")
  end
end
