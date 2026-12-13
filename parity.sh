# 応答のJSONを標準出力に出す。3実装の出力が同じなら一致。idだけは採番で変わるので除く
set -eo pipefail
B=http://b-app:3000
for u in "/products/7" "/orders/1234" "/orders?status=paid&page=3" "/reports/daily_sales?from=2026-03-01&to=2026-03-07"; do curl -sf "$B$u" | jq -S .; done
curl -s -o /dev/null -w '"missing %{http_code}"\n' $B/orders/99999999
R=$(curl -sf -w '\n%{http_code}' -X POST -H "Content-Type: application/json" -d '{"customer_id":5,"product_a":3,"product_b":4,"quantity":2}' $B/orders)
echo "\"create ${R##*$'\n'}\""; R=${R%$'\n'*}
echo "$R" | jq -S 'del(.id)'
curl -sf "$B/orders/$(echo "$R" | jq .id)" | jq -S 'del(.id, .items[].id)'
