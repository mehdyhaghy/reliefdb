# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_16_000100) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"

  create_table "agent_calls", force: :cascade do |t|
    t.date "day", null: false
    t.string "channel", limit: 8, null: false
    t.string "tool", limit: 40, null: false
    t.string "client", limit: 40, null: false
    t.integer "calls", default: 0, null: false
    t.integer "errors_count", default: 0, null: false
    t.bigint "total_ms", default: 0, null: false
    t.index ["day", "channel", "tool", "client"], name: "index_agent_calls_on_day_and_channel_and_tool_and_client", unique: true
  end

  create_table "announcement_recipients", force: :cascade do |t|
    t.bigint "announcement_id", null: false
    t.bigint "user_id"
    t.string "email", null: false
    t.string "status", limit: 20, default: "pending", null: false
    t.datetime "sent_at"
    t.integer "attempts", default: 0, null: false
    t.string "error", limit: 300
    t.index ["announcement_id", "status"], name: "index_announcement_recipients_on_announcement_id_and_status"
    t.index ["announcement_id", "user_id"], name: "index_announcement_recipients_on_announcement_id_and_user_id", unique: true
    t.index ["sent_at"], name: "index_announcement_recipients_on_sent_at"
    t.index ["user_id"], name: "index_announcement_recipients_on_user_id"
  end

  create_table "announcements", force: :cascade do |t|
    t.string "subject", limit: 200, null: false
    t.text "body_html", default: "", null: false
    t.string "status", limit: 20, default: "draft", null: false
    t.jsonb "audience", default: {}, null: false
    t.datetime "scheduled_at"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.bigint "created_by_id"
    t.bigint "sent_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_announcements_on_created_by_id"
    t.index ["sent_by_id"], name: "index_announcements_on_sent_by_id"
    t.index ["status"], name: "index_announcements_on_status"
  end

  create_table "backup_requests", force: :cascade do |t|
    t.string "kind", null: false
    t.string "status", default: "queued", null: false
    t.bigint "requested_by_id"
    t.datetime "requested_at", null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.string "filename"
    t.text "error"
    t.index ["status", "requested_at"], name: "index_backup_requests_on_status_and_requested_at"
  end

  create_table "campaign_memberships", force: :cascade do |t|
    t.bigint "campaign_id", null: false
    t.integer "shelter_id", null: false
    t.text "notes"
    t.datetime "joined_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["campaign_id", "shelter_id"], name: "index_campaign_memberships_on_campaign_id_and_shelter_id", unique: true
    t.index ["campaign_id"], name: "index_campaign_memberships_on_campaign_id"
    t.index ["shelter_id"], name: "index_campaign_memberships_on_shelter_id"
  end

  create_table "campaigns", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.text "description"
    t.string "status", default: "active", null: false
    t.date "started_on"
    t.date "ended_on"
    t.integer "legacy_item_id"
    t.integer "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "network", default: false, null: false
    t.boolean "editors_only", default: false, null: false
    t.index ["legacy_item_id"], name: "index_campaigns_on_legacy_item_id", unique: true
    t.index ["slug"], name: "index_campaigns_on_slug", unique: true
    t.index ["status"], name: "index_campaigns_on_status"
  end

  create_table "categories", force: :cascade do |t|
    t.datetime "created_at"
    t.integer "lock_version", default: 0
    t.string "name"
    t.text "notes"
    t.datetime "updated_at"
    t.integer "updated_by_id"
  end

  create_table "categories_items", id: false, force: :cascade do |t|
    t.integer "category_id", null: false
    t.integer "item_id", null: false
    t.index ["category_id", "item_id"], name: "index_categories_items_on_category_id_and_item_id"
    t.index ["item_id", "category_id"], name: "index_categories_items_on_item_id_and_category_id"
  end

  create_table "conditions", force: :cascade do |t|
    t.integer "can_buy_local"
    t.integer "crate_preference"
    t.datetime "created_at"
    t.text "info_source"
    t.integer "item_id", null: false
    t.integer "load_id"
    t.integer "lock_version", default: 0
    t.boolean "must_dispose_of_urgently"
    t.text "notes"
    t.string "packaged_as", limit: 20
    t.integer "qty_needed"
    t.integer "qty_per_crate"
    t.integer "shelter_id", null: false
    t.integer "surplus_crates"
    t.integer "surplus_individual"
    t.string "type"
    t.datetime "updated_at"
    t.integer "updated_by_id"
    t.integer "urgency"
    t.index ["item_id", "type"], name: "index_conditions_on_item_id_and_type"
    t.index ["item_id"], name: "item_id"
    t.index ["shelter_id", "type", "urgency"], name: "index_conditions_on_shelter_id_and_type_and_urgency"
    t.index ["updated_at", "id"], name: "index_conditions_on_updated_at_and_id"
  end

  create_table "email_preferences", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "kind", limit: 40, null: false
    t.boolean "subscribed", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "kind"], name: "index_email_preferences_on_user_id_and_kind", unique: true
  end

  create_table "facility_type_colors", force: :cascade do |t|
    t.integer "facility_type", null: false
    t.string "color", limit: 7
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "icon", limit: 40
    t.index ["facility_type"], name: "index_facility_type_colors_on_facility_type", unique: true
  end

  create_table "faq_categories", force: :cascade do |t|
    t.datetime "created_at"
    t.integer "lock_version", default: 0
    t.string "name"
    t.integer "position"
    t.datetime "updated_at"
    t.integer "updated_by_id"
  end

  create_table "faq_entries", force: :cascade do |t|
    t.datetime "created_at"
    t.integer "faq_category_id", null: false
    t.integer "lock_version", default: 0
    t.integer "position"
    t.text "text"
    t.string "title"
    t.datetime "updated_at"
    t.integer "updated_by_id"
    t.boolean "highlighted", default: false, null: false
    t.index ["faq_category_id", "position"], name: "index_faq_entries_on_faq_category_id_and_position"
  end

  create_table "favorites", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "favoritable_type", null: false
    t.bigint "favoritable_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["favoritable_type", "favoritable_id"], name: "index_favorites_on_favoritable"
    t.index ["user_id", "favoritable_type", "favoritable_id"], name: "idx_on_user_id_favoritable_type_favoritable_id_5d402d9f0a", unique: true
  end

  create_table "histories", force: :cascade do |t|
    t.text "obj"
    t.integer "objid"
    t.string "objtype"
    t.datetime "timestamp"
    t.text "update_desc"
    t.integer "updated_by_id", null: false
    t.boolean "was_new"
    t.index ["objtype", "objid", "timestamp"], name: "index_histories_on_objtype_and_objid_and_timestamp"
  end

  create_table "ip_country_ranges", comment: "2026-10-11T00:21:09Z", force: :cascade do |t|
    t.inet "start_ip", null: false
    t.inet "end_ip", null: false
    t.string "country", limit: 2, null: false
    t.index ["start_ip"], name: "index_ip_country_ranges_on_start_ip"
  end

  create_table "items", force: :cascade do |t|
    t.datetime "created_at"
    t.integer "lock_version", default: 0
    t.string "name"
    t.text "notes"
    t.integer "qty_per_pallet"
    t.datetime "updated_at"
    t.integer "updated_by_id"
    t.datetime "archived_at"
    t.integer "archived_by_id"
    t.datetime "trashed_at"
    t.integer "trashed_by_id"
    t.index "lower((name)::text) gin_trgm_ops", name: "index_items_on_lower_name_trgm", using: :gin
    t.index "lower((name)::text)", name: "index_items_on_lower_name"
    t.index ["archived_at"], name: "index_items_on_archived_at"
    t.index ["name"], name: "index_items_on_name"
    t.index ["name"], name: "index_items_on_name_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["trashed_at"], name: "index_items_on_trashed_at"
  end

  create_table "loads", force: :cascade do |t|
    t.datetime "created_at"
    t.integer "destination_id"
    t.datetime "eta"
    t.datetime "etd"
    t.text "info_source"
    t.integer "lock_version", default: 0
    t.text "notes"
    t.datetime "ready_by"
    t.integer "routing_type"
    t.integer "source_id", null: false
    t.integer "status"
    t.string "title"
    t.integer "transport_avail"
    t.string "truck_reg"
    t.string "trucker_name"
    t.datetime "updated_at"
    t.integer "updated_by_id"
  end

  create_table "org_suggestions", force: :cascade do |t|
    t.string "name"
    t.string "place"
    t.string "website"
    t.text "details"
    t.string "contact"
    t.string "status", default: "new", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "kind", default: "organization", null: false
    t.index ["kind", "status", "created_at"], name: "index_org_suggestions_on_kind_and_status_and_created_at"
    t.index ["status", "created_at"], name: "index_org_suggestions_on_status_and_created_at"
  end

  create_table "page_texts", force: :cascade do |t|
    t.string "key", null: false
    t.string "locale", limit: 8, null: false
    t.text "body", null: false
    t.integer "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key", "locale"], name: "index_page_texts_on_key_and_locale", unique: true
  end

  create_table "resources", force: :cascade do |t|
    t.datetime "created_at"
    t.string "kind"
    t.integer "lock_version", default: 0
    t.string "name"
    t.text "notes"
    t.datetime "updated_at"
    t.integer "updated_by_id", null: false
  end

  create_table "resources_shelters", id: false, force: :cascade do |t|
    t.integer "resource_id", null: false
    t.integer "shelter_id", null: false
    t.index ["resource_id", "shelter_id"], name: "index_resources_shelters_on_resource_id_and_shelter_id"
    t.index ["shelter_id", "resource_id"], name: "index_resources_shelters_on_shelter_id_and_resource_id"
  end

  create_table "search_terms", force: :cascade do |t|
    t.string "source", null: false
    t.string "term", null: false
    t.integer "searches_count", default: 0, null: false
    t.datetime "last_searched_at", null: false
    t.index ["last_searched_at"], name: "index_search_terms_on_last_searched_at"
    t.index ["source", "term"], name: "index_search_terms_on_source_and_term", unique: true
  end

  create_table "searches", force: :cascade do |t|
    t.datetime "created_on"
    t.text "save_data"
    t.string "save_name", limit: 30
    t.datetime "updated_on"
    t.integer "user_id"
    t.index ["user_id", "save_name"], name: "index_searches_on_user_id_and_save_name"
  end

  create_table "shelters", force: :cascade do |t|
    t.text "address"
    t.string "areas_served"
    t.integer "capacity"
    t.text "cat_notes"
    t.string "client_contact_address"
    t.string "client_contact_email"
    t.string "client_contact_name"
    t.string "client_contact_phone"
    t.string "clients_must_bring"
    t.datetime "cond_updated_at"
    t.integer "cond_updated_by_id"
    t.datetime "created_at"
    t.integer "current_population"
    t.boolean "dc"
    t.integer "dc_more"
    t.integer "dc_population"
    t.integer "dc_shelters"
    t.string "eligibility"
    t.string "email"
    t.integer "facility_type"
    t.decimal "fee_amount", precision: 7, scale: 2
    t.string "fee_explanation"
    t.string "fee_is_for"
    t.integer "forklift"
    t.string "hours"
    t.text "info_source"
    t.string "is_fee_required"
    t.float "latitude"
    t.integer "loading_dock"
    t.integer "lock_version", default: 0
    t.float "longitude"
    t.string "main_phone"
    t.string "make_payable_to"
    t.string "mgt_contact"
    t.string "mgt_phone"
    t.text "mission"
    t.string "name"
    t.text "notes"
    t.string "organization"
    t.text "other_contacts"
    t.integer "pallet_jack"
    t.string "parish"
    t.string "payment_forms"
    t.date "planned_enddate"
    t.integer "red_cross_status"
    t.string "region"
    t.string "state", limit: 2
    t.integer "status"
    t.string "supply_contact"
    t.string "supply_phone"
    t.string "temp_perm"
    t.string "temp_perm_explanation"
    t.string "town"
    t.datetime "updated_at"
    t.integer "updated_by_id"
    t.integer "waiting_list"
    t.string "waiting_list_explanation"
    t.string "website"
    t.integer "workers"
    t.string "zip", limit: 12
    t.datetime "geocoded_at"
    t.string "geocode_source"
    t.string "geocode_precision"
    t.string "country", limit: 3
    t.datetime "archived_at"
    t.integer "archived_by_id"
    t.string "public_email"
    t.datetime "trashed_at"
    t.integer "trashed_by_id"
    t.string "geocode_status"
    t.index "lower((((((COALESCE(name, ''::character varying))::text || ' '::text) || (COALESCE(organization, ''::character varying))::text) || ' '::text) || (COALESCE(town, ''::character varying))::text)) gin_trgm_ops", name: "index_shelters_on_search_text_trgm", using: :gin
    t.index "lower((name)::text) gin_trgm_ops", name: "index_shelters_on_lower_name_trgm", using: :gin
    t.index ["archived_at"], name: "index_shelters_on_archived_at"
    t.index ["country"], name: "index_shelters_on_country"
    t.index ["latitude", "longitude"], name: "index_shelters_on_latitude_and_longitude"
    t.index ["name"], name: "index_shelters_on_name"
    t.index ["state", "parish", "name"], name: "index_shelters_on_state_and_parish_and_name"
    t.index ["trashed_at"], name: "index_shelters_on_trashed_at"
    t.index ["updated_at"], name: "index_shelters_on_updated_at_live", where: "(archived_at IS NULL)"
  end

  create_table "shelters_users", id: false, force: :cascade do |t|
    t.integer "shelter_id", null: false
    t.integer "user_id", null: false
    t.index ["shelter_id", "user_id"], name: "index_shelters_users_on_shelter_id_and_user_id"
    t.index ["shelter_id"], name: "su_shelter_id"
    t.index ["user_id", "shelter_id"], name: "index_shelters_users_on_user_id_and_shelter_id"
  end

  create_table "site_settings", force: :cascade do |t|
    t.string "site_name"
    t.string "site_tagline"
    t.string "site_title"
    t.string "contact_general_name"
    t.string "contact_general_email"
    t.string "contact_general_phone"
    t.string "contact_support_name"
    t.string "contact_support_email"
    t.string "donate_payee"
    t.text "donate_address"
    t.string "donate_url"
    t.string "donate_email"
    t.text "quick_links"
    t.boolean "banner_enabled", default: false, null: false
    t.string "banner_message", limit: 280
    t.string "banner_link_url"
    t.string "banner_link_text"
    t.string "banner_severity", default: "info", null: false
    t.datetime "banner_starts_at"
    t.datetime "banner_ends_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "site_tagline_es"
    t.text "quick_start"
    t.text "staff_ips"
    t.string "site_tagline_fr"
    t.string "site_tagline_pt"
    t.boolean "mcp_enabled", default: true, null: false
    t.string "theme", default: "relief", null: false
    t.string "email_theme", default: "relief", null: false
    t.integer "email_daily_limit", default: 150, null: false
    t.string "about_contact_name"
    t.string "about_contact_phone"
  end

  create_table "stat_log_cursors", force: :cascade do |t|
    t.string "file_name", null: false
    t.bigint "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["file_name"], name: "index_stat_log_cursors_on_file_name", unique: true
  end

  create_table "stat_pageviews", force: :cascade do |t|
    t.bigint "stat_visit_id", null: false
    t.datetime "occurred_at", null: false
    t.string "path", limit: 500, null: false
    t.index ["occurred_at"], name: "index_stat_pageviews_on_occurred_at"
    t.index ["stat_visit_id"], name: "index_stat_pageviews_on_stat_visit_id"
  end

  create_table "stat_staff_keys", force: :cascade do |t|
    t.string "visitor_key", limit: 32, null: false
    t.datetime "created_at", null: false
    t.index ["visitor_key"], name: "index_stat_staff_keys_on_visitor_key", unique: true
  end

  create_table "stat_visits", force: :cascade do |t|
    t.string "visitor_key", limit: 32, null: false
    t.datetime "started_at", null: false
    t.datetime "ended_at", null: false
    t.integer "pageviews", default: 0, null: false
    t.string "entry_path", limit: 500
    t.string "exit_path", limit: 500
    t.string "referrer_host", limit: 255
    t.string "country", limit: 2
    t.string "browser", limit: 40
    t.string "os", limit: 40
    t.string "device", limit: 20
    t.boolean "staff", default: false, null: false
    t.string "language", limit: 8
    t.string "client", limit: 40
    t.index ["ended_at"], name: "index_stat_visits_on_ended_at"
    t.index ["started_at"], name: "index_stat_visits_on_started_at"
    t.index ["visitor_key", "ended_at"], name: "index_stat_visits_on_visitor_key_and_ended_at"
  end

  create_table "users", force: :cascade do |t|
    t.datetime "created_at"
    t.datetime "delete_after"
    t.integer "deleted", default: 0
    t.string "email"
    t.string "firstname"
    t.string "lastname"
    t.datetime "logged_in_at"
    t.string "login"
    t.string "password_digest"
    t.boolean "priv_admin"
    t.boolean "priv_new_shelters"
    t.boolean "priv_read"
    t.boolean "priv_read_sensitive"
    t.boolean "priv_write"
    t.string "role"
    t.string "salt"
    t.string "salted_password"
    t.string "security_token"
    t.datetime "token_expiry"
    t.datetime "updated_at"
    t.integer "verified", default: 0
    t.string "country", limit: 3
    t.datetime "emails_off_at"
    t.index ["email"], name: "index_users_on_email"
    t.index ["login"], name: "index_users_on_login"
  end

  add_foreign_key "announcement_recipients", "announcements", on_delete: :cascade
  add_foreign_key "announcement_recipients", "users", on_delete: :nullify
  add_foreign_key "announcements", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "announcements", "users", column: "sent_by_id", on_delete: :nullify
  add_foreign_key "campaign_memberships", "campaigns"
  add_foreign_key "email_preferences", "users", on_delete: :cascade
  add_foreign_key "favorites", "users"
  add_foreign_key "stat_pageviews", "stat_visits", on_delete: :cascade
end
