Rails.application.routes.draw do
  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  resource :registration, only: :create
  resource :session, only: [ :create, :destroy ]
  get "me" => "me#show"

  resources :memes, only: [ :index, :show, :create, :destroy ] do
    resource :laugh, only: [ :create, :destroy ]
  end
end
