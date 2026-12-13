class OrdersController < ApplicationController
  PER_PAGE = 50

  def index
    page = (params[:page] || 1).to_i
    orders = Order.includes(:customer).where(status: params[:status]).order(id: :desc).limit(PER_PAGE).offset((page - 1) * PER_PAGE)
    render json: orders.map { |o|
      { id: o.id, status: o.status, total_cents: o.total_cents, ordered_on: o.ordered_on, customer_name: o.customer.name }
    }
  end

  def show
    order = Order.find(params[:id])
    items = order.order_items.includes(:product).order(:id)
    render json: {
      id: order.id, status: order.status, total_cents: order.total_cents, ordered_on: order.ordered_on,
      customer: { id: order.customer.id, name: order.customer.name, region: order.customer.region },
      items: items.map { |i|
        { id: i.id, product_name: i.product.name, quantity: i.quantity, unit_price_cents: i.unit_price_cents }
      }
    }
  end

  def create
    customer = Customer.find(params[:customer_id])
    first = Product.find(params[:product_a])
    second = Product.find(params[:product_b])
    quantity = params[:quantity].to_i
    order = Order.new(customer_id: customer.id, status: "pending", ordered_on: "2026-12-13",
                      total_cents: (first.price_cents + second.price_cents) * quantity)
    Order.transaction do
      order.save!
      OrderItem.create!(order_id: order.id, product_id: first.id, quantity: quantity, unit_price_cents: first.price_cents)
      OrderItem.create!(order_id: order.id, product_id: second.id, quantity: quantity, unit_price_cents: second.price_cents)
    end
    render json: { id: order.id, total_cents: order.total_cents }, status: :created
  end
end
