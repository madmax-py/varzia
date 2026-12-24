Rails.application.routes.draw do
  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  resource :registration, only: :create
  resource :session, only: [ :create, :destroy ]
  resource :me, only: [ :show, :update ], controller: "me"

  resources :users, only: [ :index, :show ], param: :username do
    resource :follow, only: [ :create, :destroy ]
  end

  resource :ranking, only: :show
  resources :notifications, only: :index do
    get :unread_count, on: :collection
    post :read, on: :collection
  end
  resources :tags, only: [ :index, :show ], param: :slug

  resources :memes, only: [ :index, :show, :create, :destroy ] do
    resource :laugh, only: [ :create, :destroy ], controller: "reactions", defaults: { reaction: "laughs" }
    resource :skull, only: [ :create, :destroy ], controller: "reactions", defaults: { reaction: "skulls" }
    resources :comments, only: [ :index, :create ]
  end
  resources :comments, only: :destroy
end
