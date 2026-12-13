class Order < ApplicationRecord
  STATUSES = %w[pending paid shipped cancelled].freeze

  belongs_to :customer
  has_many :order_items

  validates :status, inclusion: { in: STATUSES }
  validates :ordered_on, presence: true
end
