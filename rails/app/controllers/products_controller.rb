class ProductsController < ApplicationController
  def show
    product = Product.find(params[:id])
    render json: { id: product.id, name: product.name, price_cents: product.price_cents }
  end
end
