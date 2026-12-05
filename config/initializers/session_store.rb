# Configure session store for the Relief2025 application
Rails.application.config.session_store :cookie_store,
  key: "_reliefdb_session_id",
  secure: Rails.env.production?,
  httponly: true,
  same_site: :lax
