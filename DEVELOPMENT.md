# Development

## Local stack

```sh
cp .env.docker.example .env.docker   # set POSTGRES_PASSWORD
./bin/dev                            # Pingap on http://localhost:3000 (RELIEF_PORT to change)
docker compose exec web bin/rails console
docker compose down                  # stop; volumes are kept
```

Runs Pingap, Rails (development), PostgreSQL 19.0, Valkey and the backup worker; only Pingap publishes a port, on localhost. Host tools need Ruby 4.1.0 (`.ruby-version`).

## Tests and checks

Development and tests use PostgreSQL only (no SQLite). Outside Docker, set `POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_USER`, `POSTGRES_PASSWORD` and `POSTGRES_DB` / `POSTGRES_TEST_DB` (defaults: `127.0.0.1:5432`, `relief_development` / `relief_test`):

```sh
bin/rails db:test:prepare test
bun install                          # once: Biome and Playwright (dev tools only; the app has no JS build)
bunx playwright install chromium-headless-shell   # once, and after each Playwright update
bin/rails test:system                # headless Chromium through Playwright
bin/lint                             # RuboCop, erb_lint, Biome and Brakeman; expected: only the 2 Brakeman warnings below
(cd deploy/backups && python3 -m unittest)
```

Brakeman lists two possible SQL injections that were reviewed on 2027-01-02 and are false alarms, so `bin/lint` ends with an error status: `Announcement.audience_users` (every place is quoted by `sanitize_sql_array`) and `VisitorStatsReport#grouped` (column names come from the code only). Look into any other warning.

PDF tests need `typst` on `PATH` (in both images; `TYPST_BIN` overrides).

## Conventions

- **Layout**: every page uses `layouts/modern.html.erb`; page-specific assets go in `content_for :head`.
- **JavaScript**: Stimulus controllers in `app/javascript/controllers`, registered in `app/javascript/relief_ui.js`. No Turbo, no inline handlers.
- **Styles**: app classes in `app/assets/stylesheets/application.css`; no `<style>` blocks (keeps the CSP enforceable). Colors, fonts, corners and shadows are theme tokens (`var(--color-primary)`, `--font-sans`, `--radius-control`...) from `app/assets/tailwind/themes.css`: `@theme` is the default theme and each `:root[data-theme="key"]` block is another theme admins can pick for the website and for emails (add its name in `config/locales/views/e_admin.*.yml` under `themes`). Use a token, never a literal color. Tailwind CSS v4 (`tailwindcss-rails`, no Node) builds the tokens and any utility classes used in views to `app/assets/builds/tailwind.css`; the dev server, tests and `assets:precompile` rebuild it (`bin/rails tailwindcss:build` by hand).
- **Icons**: `icon("name")` inlines Tabler SVGs from `app/assets/icons`.
- **Text**: UI strings in `config/locales/*.yml`, every key in `en`, `es` (Latin American), `fr` (Standard International) and `pt-BR` (`test/i18n_completeness_test.rb` checks keys and `%{placeholders}`); languages and their addresses come from `SiteLanguage`; dates via `updated_stamp`. Stored text is UTF-8: models normalize text on save (`TextEncodingRepair`).
- **History**: `Auditable` records facility, need/availability, item and category changes with the signed-in editor (`Current.user`).
- **Sorting**: `ApplicationRecord.blank_last_sort` (case-insensitive, blanks last).
- **Authorization**: actions must appear in `ApplicationController::PRIV_TABLE`; admin-only controllers live under `Admin::`.
- **Routes**: declare only implemented actions.
- **Addresses**: don't assume the US. US-only rules (state, County, ZIP format, Census geocoder) are gated on `country == "US"`, never removed.
- **Commits**: no AI attribution; licenses must stay permissive (record new ones in the README table).

## Key code

| Area | Files |
| --- | --- |
| Campaign PDF | `ResourceGuidePdf`, `app/pdfs/resource_guide.typ`, `vendor/fonts/go` |
| Admin XLSX export | `FacilitySpreadsheet` |
| Geocoding | `FacilityGeocoder`, `GeocodeFacilityJob`, `lib/tasks/geocode.rake`; `MapRegions` (state and country boxes), `MapPositionRepair` (`lib/tasks/map_positions.rake`) |
| Campaigns | `Campaign`, `CampaignMembership`, `LegacyCampaignConverter` |
| Data quality | `DataQualityReport` |
| Activity | `ActivityReport`, `SearchTerm` |
| Visitor stats | `VisitorLogIngest` (Pingap access log → `stat_visits`, `stat_pageviews`), `VisitorStatsReport`, `StatsHelper` (SVG chart), `VisitorStatsJob` |
| Settings | `SiteSetting` (cached; defaults match the original pages) |
| Languages | `SiteLanguage` (prefixes, `lang`/hreflang tags, picker), `ApplicationController#switch_locale`, `SeoHelper`, `DistanceHelper` |
| Agents (API, MCP, WebMCP) | `PublicResourceSearch`, `PublicResourceResponse` (shared answer), `Api::ResourcesController`, `McpController` + `ReliefMcp` tools, `AgentLimits`, `AgentCall` (daily counts), `config/initializers/mcp.rb`, `app/javascript/webmcp_tools.js` |
| Addresses | `Shelter::US_ZIP` / `POSTAL_CODE`, `country_fields_controller.js`, `AddressCheck`, `FacilityCleanup.state_for_zip`, `PlaceLocator` |
| Item filter | `ConditionItemFilter` |
| Street map on the full map, names in the page's language | `app/javascript/street_map.js`, `app/assets/maps/street-map.json` (written by `script/build_map_style.mjs`), `vendor/javascript/maplibre-gl` |
| Lists (grid, tab-wide filters) | `app/javascript/data_grid.js`, `GridFilters`, `MapFilters`, `FilterChipsHelper` (active-filter chips beside the count) |
| Archive and trash | `Archivable` (hidden by default scope; admins: "Show archived"), `Admin::ArchiveController`, `TrashPurgeJob` (deletes trash after 30 days; runs daily inside the web server, or `bin/rails trash:purge`) |
| Rich text editor | `app/javascript/controllers/rich_editor_controller.js`, `vendor/javascript/lexxy.js` (no Action Text) |
| Resource book PDF | `FacilitiesController#send_resource_book`, `ResourceGuidePdf` (each facility in full; up to 2,000 facilities) |
