class ReportsController < ApplicationController
  def daily_sales
    rows = Order.where(ordered_on: params[:from]..params[:to]).group(:status).order(:status).pluck(:status, Arel.sql("COUNT(*)"), Arel.sql("SUM(total_cents)"))
    render json: rows.map { |r| { status: r[0], orders: r[1], total_cents: r[2] } }
  end
end
