Rails.application.routes.draw do
  resources :products, only: %i[show]
  resources :orders, only: %i[index show create]
  get "/reports/daily_sales", to: "reports#daily_sales"
end
