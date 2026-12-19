source "https://rubygems.org"

# Specify Ruby version
ruby "~> 4.0.10"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.4"
# Rails 8.1 passes positional options to JSON.parse; JSON 3 requires keywords.
gem "json", "~> 3.0"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# CSV parsing for geocoding batches (no longer a default gem in Ruby 4)
gem "csv"
gem "caxlsx", "~> 4.5" # XLSX export (MIT)
gem "rails-i18n", "~> 8.0" # Spanish, French and Portuguese dates, numbers and validation messages (MIT)
gem "browser", "~> 6.2" # Browser, OS, device and bot detection for visitor stats (MIT)
# Use PostgreSQL for containerized development and production
gem "pg", "~> 1.7"
# Rails.cache client for Valkey (Redis protocol).
gem "redis", "~> 6.0"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", "~> 8.2.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"

# Legacy gem for list ordering functionality
gem "acts_as_list"

# No markup processing needed - content is stored as HTML

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
gem "bcrypt", "~> 3.1.22"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false


group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false

  # ERB/HTML template linting [https://github.com/Shopify/erb_lint] (MIT)
  gem "erb_lint", "~> 0.9", require: false
end

group :development do
  # CPU profiling of replayed requests: script/profile_requests.rb (MIT)
  gem "stackprof", require: false
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
end

group :test do
  # Use system testing [https://guides.rubyonrails.org/testing.html#system-testing]
  gem "capybara"
  # Drives headless Chromium for system tests; its playwright npm version must match playwright-ruby-client.
  gem "capybara-playwright-driver", "0.5.15"
  gem "playwright-ruby-client", "1.65.1"
end

gem "phlex-rails", "~> 2.4"
gem "tailwind_merge", "~> 1.5"
gem "tailwindcss-rails", "~> 4.7" # Tailwind CSS v4 build for theme tokens and utilities (MIT)

gem "mcp", "~> 1.14" # Official MCP SDK for the public /mcp endpoint (Apache-2.0)
