# Pin npm packages by running ./bin/importmap

pin "application", to: "relief_ui.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin_all_from "app/javascript/controllers", under: "controllers"
pin "webmcp_tools"
pin "ui_strings"
pin "data_grid"
pin "map_bounds"
pin "map_controls"
pin "toast"
pin "street_map"
# The vector street map, loaded on demand by street_map.js (only on the full map).
pin "maplibre-gl", to: "maplibre-gl/maplibre-gl.js", preload: false
pin "leaflet-maplibre-gl", to: "maplibre-gl/leaflet-maplibre-gl.js", preload: false
# Rich text editor, loaded on demand by the rich-editor controller (not on every page).
pin "lexxy", to: "lexxy.js", preload: false
