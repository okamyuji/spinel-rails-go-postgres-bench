B=http://b-app:3000
for u in "/products/7" "/orders/1234" "/orders?status=paid&page=3" "/reports/daily_sales?from=2026-03-01&to=2026-03-07"; do curl -s "$B$u" | jq -S .; done
curl -s -o /dev/null -w "missing %{http_code} " $B/orders/99999999 >&2
curl -s -w " post %{http_code}\n" -X POST -H "Content-Type: application/json" -d '{"customer_id":5,"product_a":3,"product_b":4,"quantity":2}' $B/orders >&2
