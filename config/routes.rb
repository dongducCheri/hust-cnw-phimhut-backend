Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check
  namespace :api do
    namespace :v1 do
      get "test", to: "test#index"

    # User Authentication
      post "signup", to: "registrations#create"
      post "login", to: "sessions#create"
      post "logout", to: "sessions#destroy"
      get "me", to: "sessions#me"

    #Genres
      resources :genres, only: [:index, :show]
    
    #Movies & comments 
      resources :movies, only: [:index, :show] do 
        post "purchase", to: "purchases#create"
        resources :comments, only: [:index, :create]
      end
      resources :comments, only: [:destroy]
    
    #WatchLists 
      resources :watchlists, only: [:index, :create]

    get "episodes/:id/hls/master.m3u8", to: "hls#master"
    get "episodes/:id/hls/:quality/index.m3u8", to: "hls#variant"
    get "episodes/:id/hls/:quality/segments/:segment", to: "hls#segment", constraints: { segment: /[^\/]+/ }, as: :episode_hls_segment

    # Phụ đề do người dùng đóng góp (WebVTT)
    resources :episodes, only: [] do
      resources :subtitles, only: [:index, :create]
    end
    resources :subtitles, only: [:show, :destroy]

    post "wallet/deposit", to: "wallets#deposit"

    # Admin: import phim từ TMDb + upload .mp4 lên R2
      namespace :admin do
        get "tmdb_movies/:tmdb_id", to: "tmdb_movies#show", as: :tmdb_movie
        resources :movies, only: [:index, :show] do
          post :import, on: :collection
        end
        resources :episodes, only: [:show]
        resources :users, only: [:index, :show, :create, :update, :destroy] do
          patch :toggle_ban, on: :member
        end

        post   "episodes/:episode_id/upload",          to: "uploads#create"
        put    "episodes/:episode_id/upload/part",     to: "uploads#part"
        post   "episodes/:episode_id/upload/complete", to: "uploads#complete"
        delete "episodes/:episode_id/upload",          to: "uploads#destroy"
      end
    end
  end

  # Giao diện admin (single page, gọi API /api/v1/admin/*)
  get "admin", to: "admin_pages#index"
end