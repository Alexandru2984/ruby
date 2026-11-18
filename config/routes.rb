Rails.application.routes.draw do
  get "about", to: "pages#about"
  get "sitemap.xml", to: "pages#sitemap", as: :sitemap, defaults: { format: :xml }
  get "robots.txt", to: "pages#robots", defaults: { format: :text }
  resource :session
  resource :login_challenge, only: %i[ new create destroy ]
  resource :two_factor, only: %i[ new create destroy ], controller: "two_factor" do
    post :verify
    post :recovery
  end
  resource :registration, only: %i[ new create ]
  resources :passwords, param: :token
  resources :bookmarks do
    collection do
      get :export
      get :rediscover
      post :bulk
    end
    member do
      get :visit
      patch :toggle_favorite
      patch :toggle_read
      patch :archive
      patch :unarchive
      patch :recheck
      patch :snooze
      patch :unsnooze
    end
  end
  resource :import, only: %i[ new create ] do
    post :preview
  end
  resource :library, only: :show, controller: "library"
  resource :palette, only: :show, controller: "palette"
  resources :collections, except: :index do
    resource :share, only: %i[ create destroy ], controller: "collection_shares"
  end
  resources :saved_searches, except: :index
  resources :tags, only: %i[ edit update destroy ]
  resource :settings, only: :show
  resource :account_password, only: :update
  resources :account_sessions, only: :destroy do
    delete :others, on: :collection
  end
  resource :stats, only: :show, controller: "stats"
  resources :api_tokens, only: %i[ create destroy ] do
    post :rotate, on: :member
    delete :all, on: :collection, action: :destroy_all
  end
  # Keep previously rendered management forms routable after the upgrade.
  post "api_token", to: "api_tokens#create", as: :legacy_api_token
  delete "api_token", to: "api_tokens#destroy_legacy"
  resource :public_share, only: %i[ create destroy ]
  get "shared/collections/:token" => "shared_collections#show", as: :shared_collection
  get "shared/:token" => "shared_bookmarks#show", as: :shared_bookmarks

  namespace :api do
    namespace :v1 do
      resources :bookmarks, only: %i[ index show create update destroy ]
    end
  end
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Defines the root path route ("/")
  # Visitors without a session cookie (and crawlers) get the landing page at
  # "/"; members go straight to their library.
  get "/", to: "pages#home", constraints: ->(request) { request.cookie_jar.signed[:session_id].blank? }
  root "bookmarks#index"
end
