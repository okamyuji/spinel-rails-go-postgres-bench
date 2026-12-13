#!/bin/bash
# plan_cache_mode=auto のとき、一覧の処理件数がアプリの再起動ごとにどう変わるか
cd "$(dirname "$0")"; q(){ docker exec b-pg psql -U postgres -d shop -qAt "$@"; }
restore(){ q -c "alter system reset session_preload_libraries" -c "alter system reset auto_explain.log_min_duration" -c "alter system reset auto_explain.sample_rate" -c "alter system reset plan_cache_mode" -c "select pg_reload_conf()" >/dev/null; }
trap restore EXIT; trap 'exit 130' INT TERM
q -c "alter system set session_preload_libraries='auto_explain'" -c "alter system set auto_explain.log_min_duration='4ms'" -c "alter system set auto_explain.sample_rate=0.005"
for M in auto force_custom_plan; do q -c "alter system set plan_cache_mode=$M" -c "select pg_reload_conf()" >/dev/null
for A in go rails spinel; do for k in 1 2 3 4; do
 q -c "DELETE FROM order_items WHERE order_id>200000" -c "DELETE FROM orders WHERE id>200000" -c "VACUUM ANALYZE"; ./up.sh $A || exit 1
 docker exec -e SC=list b-load wrk -t2 -c32 -d3s -s /load.lua http://b-app:3000 >/dev/null
 V=$(docker exec -e SC=list b-load wrk -t2 -c32 -d6s -s /load.lua http://b-app:3000 | awk '/^RES/{print $3"\t"$6; n=1} END{exit !n}') || exit 1
 echo -e "$M\t$A\t$k\t$V"
done; done; done
