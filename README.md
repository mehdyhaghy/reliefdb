# Relief Coordination Database

Coordinates disaster relief: which facilities and organizations exist, what they need or offer, where they are, and which relief campaigns they support. Live at [reliefdb.org](https://reliefdb.org). Originally a Rails 1 app (citizencommandcenter.org), now Rails 8.1.

## Architecture

![ReliefDB architecture](docs/architecture.svg)

One server runs everything with Docker Compose. Only Pingap is reachable from the internet; the app, database and cache stay on a private Docker network. Deploys swap in a standby web container, so visitors see no downtime. Edit the diagram in [docs/architecture.drawio](docs/architecture.drawio) with draw.io, then export it to SVG.

## Features

- **Facilities**: searchable grid (recently updated first, 100 rows a page) by name, city, state or country name, with a campaign filter; Website in the first view; printable resource book (PDF, up to 50 pages of the most recently updated open facilities). Facility pages: items first (long lists fold), about and notes beside them, contacts, map and change history; management tools last.
- **Availability/Needs**: per-item grid with an item search, a place search and a multi-select item filter; a "Showing" line under the title says what the list is narrowed to, so item links can be shared. "Add several items" lists items in folded categories. Need/availability matches start within 50 miles (10/250/any; shown in km on non-English pages), with the radius on the map.
- **Lists follow the tab**: the place search and country/state/city filters carry between Facilities, Availability/Needs and the map in the same browser tab; Reset clears them.
- **Map** (home, `/map`): Leaflet + OpenStreetMap; opens on the whole world; search by name, city, country or item; near a place or the browser's location; filter by campaign; "View list" opens the same facilities as a list. Place names are in the page's language. Facilities without an address are placed at their city, state or country (lighter marker). The URL keeps the view, so links can be shared.
- **Campaigns** (`/campaigns`): Natural Disasters (by when the first facility joined) and On-going Causes (by latest activity); facilities join them; recent campaigns on the home page; printable PDF guide per campaign; admins add them from the page.
- **Suggestions**: anyone can suggest an organization or send feedback from the Contact page, without an account; admins handle them in Admin › Suggestions. Every page links to the FAQ answer on vetting: organizations are listed, not vetted.
- **Accounts**: read, write, new-facility, sensitive-read and admin privileges; bcrypt with transparent legacy-password migration; signing in or out keeps the page; saved searches (up to 1000, renamable) and favorites.
- **Admin**: users, site settings and announcement banner, announcement emails, campaigns, activity dashboard, data quality worklists (CSV), full facility export (XLSX), categories, FAQ, Quick Start (rich text editor, no HTML), backups (scheduled and on demand), sent mail.
- **Languages**: English, Latin American Spanish (`/es`, `es-419`), Standard International French (`/fr`) and Brazilian Portuguese (`/pt-br`), one address per language with hreflang and sitemaps; admin pages are English only. Distances in miles on English pages, km elsewhere.
- **Addresses worldwide**: postal codes as written locally; the US state, County and the 5-digit/ZIP+4 check apply to US facilities only, which keep their ZIP and state data quality checks.
- **Agents**: public JSON search API (`/api/facilities`, `/api/availability`), a public read-only MCP server (`/mcp`, Streamable HTTP, stateless; limited per address, per day and in total, with an admin switch and usage in Admin › Activity) and the same tools as WebMCP for AI assistants in the browser.
- **Phones**: the main links are in the menu, the home page search folds its less used fields under "More options", result grids become cards; pages fit 360 px.
- **Browsers**: Chrome and Firefox 100, Safari 15.4, Opera 85 and newer. Older CSS support matters: some editors use Chrome 109 on Windows 7.

## Stack and licenses

ReliefDB is released under the MIT License (see `LICENSE`). Report security problems privately (see `SECURITY.md`).

Rule: every component must be permissively licensed (MIT, Apache-2.0, BSD, ISC or equivalent).

| Component | Version | License |
| --- | --- | --- |
| Ruby / Rails | 4.1.0 / 8.1.4.1 | BSD-2-Clause / MIT |
| Puma | 8.2.1 | BSD-3-Clause |
| PostgreSQL | 19.0 | PostgreSQL License |
| Valkey (Rails cache) | 9.2.2 | BSD-3-Clause |
| Pingap (proxy, TLS) | 0.20.0 | Apache-2.0 |
| Stimulus + importmap | — | MIT |
| Tailwind CSS (tailwindcss-rails + standalone CLI; theme tokens) | 4.7.1 / 4.3.5 | MIT |
| AG Grid Community | 37.0.0 | MIT |
| Tabler Icons | 3.65.0 | MIT |
| Leaflet / Supercluster | 1.9.4 / 9.1.0 | BSD-2-Clause / ISC |
| MapLibre GL / maplibre-gl-leaflet (full map's street map) | 6.23.1 / 0.1.4 | BSD-3-Clause / ISC |
| VersaTiles Style (generates the street map's look, `script/build_map_style.mjs`) | 9.3.1 | MIT |
| Typst (PDF) + Go fonts | 0.15.1 | Apache-2.0 / BSD-3-Clause |
| caxlsx (XLSX) + rubyzip | 4.5.0 / 3.10.2 | MIT / BSD-2-Clause |
| browser (visitor stats: browser, OS, device, bots) | 6.2.0 | MIT |
| rails-i18n (dates, numbers, validation messages) | 8.1.2 | MIT |
| MCP Ruby SDK (`mcp`, public `/mcp`) + json_schemer | 1.16.0 / 2.5.0 | Apache-2.0 / MIT |
| Mailpit (test mail) | 1.35.2 | MIT |
| erb_lint + better_html (dev lint) | 0.9.0 / 2.2.1 | MIT / MIT |
| Biome (dev lint) | 2.6.12 | MIT or Apache-2.0 |
| Playwright (system tests) + Ruby driver | 1.66.1 / 0.5.17 | Apache-2.0 / MIT |
| Lexxy rich text editor (vendored; bundles Lexical, Prism, marked: MIT; DOMPurify: Apache-2.0) | 1.0.7 | MIT |

Data services: OpenStreetMap tiles (images, and vector tiles on the full map) and Nominatim (ODbL, attributed); US Census geocoder (public domain). System fonts only.

## Quick start

```sh
cp .env.docker.example .env.docker   # set a database password
./bin/dev                            # http://localhost:3000
```

- Development and tests: [DEVELOPMENT.md](DEVELOPMENT.md)
- Production, data tasks, backups: [deploy/README.md](deploy/README.md)
- Legacy accounts: [deploy/USER_MIGRATION.md](deploy/USER_MIGRATION.md)
