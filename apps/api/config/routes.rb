Rails.application.routes.draw do
  # GET /health is answered by HealthMiddleware (config/initializers/health_middleware.rb).

  scope "api/v1", module: "api/v1", as: "api_v1" do
    get "config", to: "config#show"

    get "setup", to: "setup#show"
    post "setup", to: "setup#create"

    post "auth/login", to: "auth#login"
    delete "auth/logout", to: "auth#logout"
    post "auth/password/forgot", to: "auth#forgot_password"
    get "auth/password/reset", to: "auth#reset_password_account"
    post "auth/password/reset", to: "auth#reset_password"
    get "auth/invitation", to: "auth#invitation_account"
    post "auth/invitation/accept", to: "auth#accept_invitation"

    get "users/me", to: "users#me"
    patch "users/me", to: "users#update_me"
    resources :users, only: %i[index create update] do
      post :reset_password, on: :member
    end

    resource :organization, only: %i[show update]
    get "dashboard/stats", to: "dashboard#stats"

    get "system/status", to: "system#status"
    # Folders the watched-folder form can pick from (the gem's /watched_folders is mounted below).
    get "watched_folder_choices", to: "watched_folder_choices#index"
    post "system/checks/:name", to: "system#check", as: :system_check

    resources :app_passwords, only: %i[index create destroy]
    # WebDAV drop folders, for the dav service only (the main Caddy refuses these from
    # outside): authorize is asked before each request; /dav and /dav/ go to root.
    get "dav/authorize", to: "dav#authorize"
    get "dav/root", to: "dav#root"

    get "backups", to: "backups#show"
    post "backups", to: "backups#create"
    patch "backups/schedule", to: "backups#schedule"
    get "server_helper", to: "server_helper#show"
    post "server_helper/jobs", to: "server_helper#create"
    get "server_helper/jobs/:id", to: "server_helper#job"

    # Events: guests without an account send photos and videos, which are reviewed here.
    # Only with EVENTS_ENABLED=true (DCubby.events_enabled?); when off, these paths answer 404.
    constraints(->(_request) { DCubby.events_enabled? }) do
      resources :events, only: %i[index show create update destroy] do
        member do
          post :publish
          post :close
          post :invitations
        end
        resources :guests, only: %i[index update], controller: "event_guests"
        resources :submissions, only: :index, controller: "event_submissions"
      end
      resources :event_submissions, only: :show do
        member do
          post :approve
          post :reject
          post :restore
        end
      end
      get "assets/:asset_id/submitter", to: "event_submissions#submitter"

      # What guests' devices call. Signing up is public; the rest needs the device's token.
      namespace :guest do
        get "events/:token", to: "signups#event"
        get "events/:token/qr", to: "signups#qr"
        post "events/:token/signups", to: "signups#create"
        post "signups/:uid/code", to: "signups#resend"
        post "signups/:uid/confirm", to: "signups#confirm"
        resources :submissions, only: %i[index show create] do
          put :chunk, on: :member
        end
      end
    end
  end

  # The DAM API (assets, tags, smart folders, drop zones, groups, ...).
  scope "api/v1" do
    mount Dam::Engine, at: "/"
  end
end
