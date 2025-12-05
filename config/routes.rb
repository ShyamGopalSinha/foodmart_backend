Rails.application.routes.draw do
  # ------------------------------
  # Health Check
  # ------------------------------
  get "up", to: "rails/health#show", as: :rails_health_check

  # ------------------------------
  # Devise Auth (JSON)
  # ------------------------------
  devise_for :users,
             controllers: {
               sessions: 'users/sessions',
               registrations: 'users/registrations',
               omniauth_callbacks: 'users/omniauth_callbacks'
             },
             defaults: { format: :json }

  # ------------------------------
  # Google OAuth
  # ------------------------------
  post '/api/auth/google', to: 'api/sessions#google_login'
  post '/auth/google/token', to: 'sessions#google_token'
  get  '/users/auth/failure', to: redirect('/')

  # ------------------------------
  # Dashboard / Products
  # ------------------------------
  get  "/products",          to: "dashboards#summary"
  get  "/products/:id",      to: "dashboards#show"
  get  "/products/:id/edit", to: "dashboards#edit"
  post "/add_products",      to: "dashboards#create"
  put  "/products/:id",      to: "dashboards#update"
  delete "/products/:id",    to: "dashboards#destroy"

  # Stock update
  post "/stocks", to: "dashboards#create_or_update_stock"

  # Count summary
  get "/counts", to: "dashboards#count"

  # ------------------------------
  # Cart & Cart Items
  # ------------------------------
  get "/cart_all_items", to: "carts#all_items"

  resources :carts, only: [:show] do
    post   :add_item,    on: :collection
    delete :remove_item, on: :collection
  end

  resources :cart_items, only: [:update, :destroy]

  # ------------------------------
  # Orders
  # ------------------------------
  resources :orders, only: [:create, :index] do
    resource :payment, only: [:create]

    # Custom actions on individual orders
    post :reorder, on: :member
    post :rate,    on: :member
  end

  # ------------------------------
  # Payments / Stripe
  # ------------------------------
  post '/create-checkout-session', to: 'payments#create'
  post '/webhooks/stripe',         to: 'webhooks#stripe'
  get  '/success',                 to: 'payments#success'
  get  '/cancel',                  to: 'payments#cancel'

  # ------------------------------
  # CORS Preflight (OPTIONS)
  # ------------------------------
  match '*path', via: [:options], to: ->(_) { [204, {}, ['']] }
  post "/orders/:id/send_sms", to: "orders#send_sms"


end
