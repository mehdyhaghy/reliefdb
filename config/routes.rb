Rails.application.routes.draw do
  # Path helpers given a record (shelter_path(shelter)) must not take it as the optional locale.
  default_url_options locale: nil
  get "/sitemap.xml", to: "sitemaps#index", defaults: { format: :xml }
  get "/sitemaps/:name.xml", to: "sitemaps#show", as: :sitemap, constraints: { name: /[a-z0-9-]+/ }, defaults: { format: :xml }
  get "/robots.txt", to: "sitemaps#robots", defaults: { format: :text }
  # Health check for load balancers
  get "up" => "rails/health#show", as: :rails_health_check

  # Public pages in English at their plain address and in the other languages under their prefix
  # (/es, /fr, /pt-br; SiteLanguage). Admin pages and the API stay English only, outside the scope.
  scope "(:locale)", locale: SiteLanguage::ROUTE do
    # Root route - main application page
    root "map#index"

    # Facility map (Leaflet + OpenStreetMap)
    get "map", to: "map#index", as: :map
    get "map/facilities", to: "map#facilities", as: :map_facilities, defaults: { format: :json }
    get "map/details", to: "map#details", as: :map_details, defaults: { format: :json }
    get "map/list", to: "map#list", as: :map_list
    get "map/locate", to: "map#locate", as: :map_locate, defaults: { format: :json }
    get "map/reverse", to: "map#reverse", as: :map_reverse, defaults: { format: :json }

    # Each resource lists only the actions its controller implements.
    resources :facilities, only: [] do
      collection do
        get :list
        get :filter
      end
    end

    resources :conditions do
      collection do
        get :list
        get :listall
        get :filter
      end
      member { get :matches }
    end

    resources :categories do
      collection do
        get :list
        get :admin
      end
    end

    resources :items do
      collection do
        get :list
        get :expand
      end
    end

    resources :resources do
      collection { get :list }
    end

    namespace :quick do
      resources :volunteer, only: :index do
        collection do
          get :categories
          get :list
        end
      end
      resources :start, only: :index do
        collection do
          get :edit
          match :update, via: [ :patch, :put ]
        end
      end
    end

    # Email preferences from the link in an email, without signing in (the token names the user).
    scope "email", constraints: { token: /[^\/]+/ } do
      get "preferences/:token", to: "email_preferences#show", as: :email_preferences
      patch "preferences/:token", to: "email_preferences#update"
      match "unsubscribe/:token", to: "email_preferences#unsubscribe", via: [ :get, :post ], as: :email_unsubscribe
    end

    # Account pages
    resources :user, only: :edit do
      member { post :edit }
      collection do
        match :login, via: [ :get, :post ]
        match :signup, via: [ :get, :post ]
        match :change_password, via: [ :get, :post ]
        match :forgot_password, via: [ :get, :post ]
        post :delete
        get :restore_deleted
        get :welcome
        post :resend_verification
        get :logout
        get :user_notice, to: redirect("/user/welcome")
      end
    end

    resources :shelters do
      resources :campaign_memberships, only: [ :create, :destroy ]
      collection do
        get :list
        get :check_address
        match :quickedit, via: [ :get, :post ]
      end
      member do
        patch :quickupdate
        get :map_status, defaults: { format: :json }
        post :relocate
      end
    end


    resources :searches, only: :new do
      collection do
        post :post
        get :list
      end
    end

    resources :faq_categories do
      member do
        post :up
        post :down
      end
      collection { get :list }
    end

    # Admin-edited sections of the Help page and list guides (bug bash 261019-004).
    resources :page_texts, only: %i[edit update destroy]

    resources :faq_entries do
      member do
        post :up
        post :down
      end
      collection { get :list }
    end

    resources :campaigns, only: [ :index, :show ]
    # Networks of organizations have their own page, apart from campaigns (bug bash 261017-013).
    get "networks", to: "campaigns#networks", as: :networks

    # My favorites (bug bash 261019-005).
    get "favorites", to: "favorites#index", as: :favorites
    post "favorites/:kind/:id", to: "favorites#create", as: :add_favorite, constraints: { kind: /facility|network/ }
    delete "favorites/:kind/:id", to: "favorites#destroy", as: :remove_favorite, constraints: { kind: /facility|network/ }

    get "about/cookies", to: "about#cookie_policy", as: :cookie_policy
    post "about/cookies", to: "about#cookie_choice", as: :cookie_choice
    resources :about, only: :index do
      collection do
        get :faq
        get :help
        get :helpcondlist
        get :helpfaclist
        get :helpsearch
        get :contact
        post :suggest
        post :feedback
        get :donate
      end
    end
  end

  # Public MCP server for agents (Streamable HTTP, stateless; McpController)
  match "mcp", to: "mcp#handle", via: %i[get post delete], format: false
  # Mailjet's reports about sent emails (MailjetEventsController); the secret is in the address.
  post "mailjet/events/:secret", to: "mailjet_events#create", format: false, constraints: { secret: /[A-Za-z0-9_-]+/ }
  # Public read-only search for agents (also behind the WebMCP tools)
  namespace :api, defaults: { format: :json } do
    get "facilities", to: "resources#facilities"
    get "facilities/:id", to: "resources#facility", as: :facility, constraints: { id: /\d+/ }
    get "availability", to: "resources#availability"
  end

  get "admin/data_quality/:check", to: "admin#data_quality_check", as: :admin_data_quality_check, constraints: { check: /[a-z_]+/ }
  get "admin/backups", to: "admin#backups", as: :admin_backups
  post "admin/backups/request", to: "admin#request_backup", as: :admin_backup_request
  get "admin/mail", to: "admin#mail", as: :admin_mail
  get "admin/facilities.xlsx", to: "admin#facilities_export", as: :admin_facilities_export, format: false
  get "admin/backups/:filename", to: "admin#download_backup", as: :admin_backup_download, constraints: { filename: /[^\/]+/ }, format: false

  namespace :admin do
    get "archive", to: "archive#index", as: :archive
    post "archive/:kind/:id/online", to: "archive#bring_online", as: :archive_bring_online, constraints: { kind: /shelters|items/, id: /\d+/ }
    post "archive/:kind/:id/trash", to: "archive#trash", as: :archive_trash, constraints: { kind: /shelters|items/, id: /\d+/ }
    post "archive/:kind/:id/restore", to: "archive#restore", as: :archive_restore, constraints: { kind: /shelters|items/, id: /\d+/ }
    delete "archive/:kind/:id", to: "archive#destroy", as: :archive_destroy, constraints: { kind: /shelters|items/, id: /\d+/ }
    resources :campaigns, except: :show do
      member do
        post :add_facility
        post :add_facilities
        delete :remove_facility
      end
    end
    get "activity", to: "activity#index", as: :activity
    get "stats", to: "stats#index", as: :stats
    resource :settings, only: [ :edit, :update ] do
      get :email_preview
    end
    resources :announcements do
      get :audience_count, on: :collection
      get :who, on: :collection
      member do
        get :preview
        post :send_test
        post :deliver
        post :schedule
        post :unschedule
        post :cancel
      end
    end
    resources :suggestions, only: [ :index, :update, :destroy ] do
      post :dismiss_notice, on: :collection
      get :notice, on: :collection
    end
    resources :users, only: [ :index, :new, :create, :edit, :update ] do
      collection do
        get :new_batch
        get :export
        post :create_batch
        post :deactivate_matching
      end
      member do
        post :add_facility
        delete :remove_facility
        post :send_password_reset
        patch :update_profile
      end
    end
  end

  resources :admin, only: [] do
    collection do
      get :list
      get :facility_colors
      patch :facility_colors, action: :update_facility_colors
      get :data_quality
    end
  end

  # Error pages
  resources :errors, only: [] do
    collection do
      get :not_found
      get :unauthorized
      get :forbidden
      get :unprocessable_entity
      get :internal_server_error
      get :bad_request
    end
  end

  # Links and bookmarks from the Rails 1 site: /items/show/42 -> /items/42
  get "/:resource/show/:id", to: redirect("/%{resource}/%{id}", status: 301),
      constraints: { resource: /shelters|items|categories|conditions/, id: /\d+/ }

  # Catch-all route for 404s
  match "*path", to: "errors#not_found", via: :all
end
