package main

import (
	"context"
	"encoding/json"
	"errors"
	"log"
	"net/http"
	"os"
	"strconv"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

const perPage = 50

type server struct{ db *pgxpool.Pool }

type handler func(http.ResponseWriter, *http.Request) error

func wrap(h handler) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		err := h(w, r)
		switch {
		case err == nil:
		case errors.Is(err, pgx.ErrNoRows):
			http.Error(w, "not found", http.StatusNotFound)
		default:
			log.Print(err)
			http.Error(w, "internal error", http.StatusInternalServerError)
		}
	}
}

func writeJSON(w http.ResponseWriter, status int, v any) error {
	body, err := json.Marshal(v)
	if err != nil {
		return err
	}
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_, err = w.Write(body)
	return err
}

type product struct {
	ID         int64  `json:"id"`
	Name       string `json:"name"`
	PriceCents int64  `json:"price_cents"`
}

type querier interface {
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
}

func findProduct(ctx context.Context, q querier, id int64) (product, error) {
	var p product
	err := q.QueryRow(ctx, `SELECT id, name, price_cents FROM products WHERE id = $1`, id).Scan(&p.ID, &p.Name, &p.PriceCents)
	return p, err
}

func pathID(r *http.Request) (int64, error) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	if err != nil {
		return 0, pgx.ErrNoRows
	}
	return id, nil
}

func (s server) showProduct(w http.ResponseWriter, r *http.Request) error {
	id, err := pathID(r)
	if err != nil {
		return err
	}
	p, err := findProduct(r.Context(), s.db, id)
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusOK, p)
}

type orderRow struct {
	ID           int64  `json:"id"`
	Status       string `json:"status"`
	TotalCents   int64  `json:"total_cents"`
	OrderedOn    string `json:"ordered_on"`
	CustomerName string `json:"customer_name"`
}

// Two queries, like the includes(:customer) of the Rails app, so every implementation asks PostgreSQL for the same work.
func (s server) listOrders(w http.ResponseWriter, r *http.Request) error {
	page, err := strconv.Atoi(r.URL.Query().Get("page"))
	if err != nil || page < 1 {
		page = 1
	}
	rows, err := s.db.Query(r.Context(), `SELECT id, customer_id, status, total_cents, ordered_on, note FROM orders WHERE status = $1 ORDER BY id DESC LIMIT $2 OFFSET $3`,
		r.URL.Query().Get("status"), perPage, (page-1)*perPage)
	if err != nil {
		return err
	}
	out := make([]orderRow, 0, perPage)
	customerIDs := make([]int64, 0, perPage)
	var o orderRow
	var customerID int64
	var note *string
	if _, err = pgx.ForEachRow(rows, []any{&o.ID, &customerID, &o.Status, &o.TotalCents, &o.OrderedOn, &note}, func() error {
		out = append(out, o)
		customerIDs = append(customerIDs, customerID)
		return nil
	}); err != nil {
		return err
	}
	rows, err = s.db.Query(r.Context(), `SELECT id, name, email, region FROM customers WHERE id = ANY($1)`, customerIDs)
	if err != nil {
		return err
	}
	names := make(map[int64]string, perPage)
	var id int64
	var name, email, region string
	if _, err = pgx.ForEachRow(rows, []any{&id, &name, &email, &region}, func() error {
		names[id] = name
		return nil
	}); err != nil {
		return err
	}
	for i := range out {
		out[i].CustomerName = names[customerIDs[i]]
	}
	return writeJSON(w, http.StatusOK, out)
}

type customer struct {
	ID     int64  `json:"id"`
	Name   string `json:"name"`
	Region string `json:"region"`
}

type item struct {
	ID             int64  `json:"id"`
	ProductName    string `json:"product_name"`
	Quantity       int64  `json:"quantity"`
	UnitPriceCents int64  `json:"unit_price_cents"`
}

type orderDetail struct {
	ID         int64    `json:"id"`
	Status     string   `json:"status"`
	TotalCents int64    `json:"total_cents"`
	OrderedOn  string   `json:"ordered_on"`
	Customer   customer `json:"customer"`
	Items      []item   `json:"items"`
}

func (s server) showOrder(w http.ResponseWriter, r *http.Request) error {
	ctx := r.Context()
	id, err := pathID(r)
	if err != nil {
		return err
	}
	var o orderDetail
	if err := s.db.QueryRow(ctx, `SELECT id, customer_id, status, total_cents, ordered_on FROM orders WHERE id = $1`, id).
		Scan(&o.ID, &o.Customer.ID, &o.Status, &o.TotalCents, &o.OrderedOn); err != nil {
		return err
	}
	if err := s.db.QueryRow(ctx, `SELECT name, region FROM customers WHERE id = $1`, o.Customer.ID).Scan(&o.Customer.Name, &o.Customer.Region); err != nil {
		return err
	}
	rows, err := s.db.Query(ctx, `SELECT id, product_id, quantity, unit_price_cents FROM order_items WHERE order_id = $1 ORDER BY id`, id)
	if err != nil {
		return err
	}
	var it item
	var productID int64
	var productIDs []int64
	o.Items = []item{}
	if _, err = pgx.ForEachRow(rows, []any{&it.ID, &productID, &it.Quantity, &it.UnitPriceCents}, func() error {
		o.Items = append(o.Items, it)
		productIDs = append(productIDs, productID)
		return nil
	}); err != nil {
		return err
	}
	rows, err = s.db.Query(ctx, `SELECT id, name FROM products WHERE id = ANY($1)`, productIDs)
	if err != nil {
		return err
	}
	names := map[int64]string{}
	var pid int64
	var name string
	if _, err = pgx.ForEachRow(rows, []any{&pid, &name}, func() error { names[pid] = name; return nil }); err != nil {
		return err
	}
	for i := range o.Items {
		o.Items[i].ProductName = names[productIDs[i]]
	}
	return writeJSON(w, http.StatusOK, o)
}

type createRequest struct {
	CustomerID int64 `json:"customer_id"`
	ProductA   int64 `json:"product_a"`
	ProductB   int64 `json:"product_b"`
	Quantity   int64 `json:"quantity"`
}

func (s server) createOrder(w http.ResponseWriter, r *http.Request) error {
	ctx := r.Context()
	var req createRequest
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<16)).Decode(&req); err != nil || req.Quantity <= 0 {
		http.Error(w, "invalid request", http.StatusUnprocessableEntity)
		return nil
	}
	var customerID int64
	if err := s.db.QueryRow(ctx, `SELECT id FROM customers WHERE id = $1`, req.CustomerID).Scan(&customerID); err != nil {
		return err
	}
	a, err := findProduct(ctx, s.db, req.ProductA)
	if err != nil {
		return err
	}
	b, err := findProduct(ctx, s.db, req.ProductB)
	if err != nil {
		return err
	}
	total := (a.PriceCents + b.PriceCents) * req.Quantity
	var orderID int64
	err = pgx.BeginFunc(ctx, s.db, func(tx pgx.Tx) error {
		if err := tx.QueryRow(ctx, `INSERT INTO orders (customer_id, status, total_cents, ordered_on) VALUES ($1, 'pending', $2, '2026-12-13') RETURNING id`, customerID, total).Scan(&orderID); err != nil {
			return err
		}
		for _, p := range []product{a, b} {
			if _, err := tx.Exec(ctx, `INSERT INTO order_items (order_id, product_id, quantity, unit_price_cents) VALUES ($1, $2, $3, $4)`, orderID, p.ID, req.Quantity, p.PriceCents); err != nil {
				return err
			}
		}
		return nil
	})
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusCreated, map[string]int64{"id": orderID, "total_cents": total})
}

type salesRow struct {
	Status     string `json:"status"`
	Orders     int64  `json:"orders"`
	TotalCents int64  `json:"total_cents"`
}

func (s server) dailySales(w http.ResponseWriter, r *http.Request) error {
	rows, err := s.db.Query(r.Context(), `SELECT status, COUNT(*), SUM(total_cents) FROM orders WHERE ordered_on BETWEEN $1 AND $2 GROUP BY status ORDER BY status`,
		r.URL.Query().Get("from"), r.URL.Query().Get("to"))
	if err != nil {
		return err
	}
	out, err := pgx.CollectRows(rows, pgx.RowToStructByPos[salesRow])
	if err != nil {
		return err
	}
	return writeJSON(w, http.StatusOK, out)
}

func main() {
	cfg, err := pgxpool.ParseConfig(os.Getenv("DATABASE_URL"))
	if err != nil {
		log.Fatal(err)
	}
	cfg.MaxConns = 10
	db, err := pgxpool.NewWithConfig(context.Background(), cfg)
	if err != nil {
		log.Fatal(err)
	}
	s := server{db}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /products/{id}", wrap(s.showProduct))
	mux.HandleFunc("GET /orders", wrap(s.listOrders))
	mux.HandleFunc("GET /orders/{id}", wrap(s.showOrder))
	mux.HandleFunc("POST /orders", wrap(s.createOrder))
	mux.HandleFunc("GET /reports/daily_sales", wrap(s.dailySales))
	log.Fatal(http.ListenAndServe(":3000", mux))
}
