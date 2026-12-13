ActiveRecord::Schema[8.1].define(version: 2026_12_13_000001) do
  create_table "customers", force: :cascade do |t|
    t.string "name", null: false
    t.string "email", null: false
    t.string "region", null: false
    t.index ["email"], name: "index_customers_on_email", unique: true
  end

  create_table "products", force: :cascade do |t|
    t.string "name", null: false
    t.integer "price_cents", null: false
  end

  create_table "orders", force: :cascade do |t|
    t.bigint "customer_id", null: false
    t.string "status", null: false
    t.integer "total_cents", null: false
    t.string "ordered_on", null: false
    t.string "note"
    t.index ["customer_id"], name: "index_orders_on_customer_id"
    t.index ["status", "id"], name: "index_orders_on_status_and_id"
    t.index ["ordered_on"], name: "index_orders_on_ordered_on"
  end

  create_table "order_items", force: :cascade do |t|
    t.bigint "order_id", null: false
    t.bigint "product_id", null: false
    t.integer "quantity", null: false
    t.integer "unit_price_cents", null: false
    t.index ["order_id"], name: "index_order_items_on_order_id"
  end
end
