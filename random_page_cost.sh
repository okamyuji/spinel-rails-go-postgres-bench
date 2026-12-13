#!/bin/bash
# random_page_costの影響を、実装ごとに作りたてのDBで比べる
set -euo pipefail
cd "$(dirname "$0")"; PW=$(cat .pw)
clean(){ docker rm -fv r-pg r-app r-load >/dev/null 2>&1 || true; }
clean; trap clean EXIT; trap 'exit 130' INT TERM
docker run -d --name r-pg --network bnet --cpuset-cpus 2-5 --shm-size 512m -e POSTGRES_PASSWORD="$PW" -e POSTGRES_DB=tpl postgres:17@sha256:97fb53376be3e4fb1a8a61421daa69dcc3bf2fa39bda3259f5245f9a455af1a9 -c shared_buffers=1GB -c max_connections=50 -c max_wal_size=4GB >/dev/null
ready(){ docker exec r-pg psql -h 127.0.0.1 -U postgres -d tpl -c 'select 1' >/dev/null 2>&1; }
for _ in $(seq 1 60); do ready && break; sleep 1; done
ready || { docker logs --tail 20 r-pg; exit 1; }
docker exec -i r-pg psql -q -v ON_ERROR_STOP=1 -U postgres -d tpl < seed.sql
docker run -d --name r-load --network bnet --cpuset-cpus 6-7 b-wrk sleep infinity >/dev/null; sed 's#b-app#r-app#' load.lua | docker exec -i r-load sh -c 'cat > /load.lua'
p(){ docker exec r-pg psql -v ON_ERROR_STOP=1 -U postgres -d postgres -qAt "$@"; }
load(){ docker exec -e SC=$1 r-load wrk -t2 -c32 -d$2s --timeout 10s -s /load.lua http://r-app:3000 | awk '/^RES/{print $3"\t"$6"\t"$7; n=1} END{exit !n}'; }
app(){ docker rm -f r-app >/dev/null 2>&1 || true; case $1 in rails) E=(-e WEB_CONCURRENCY=2 -e RAILS_MAX_THREADS=5 -e RAILS_LOG_LEVEL=warn);; spinel) E=(-e DATABASE_POOL_SIZE=10 -e RAILS_ENV=production -e BINDING=0.0.0.0);; go) E=(-e GOMAXPROCS=2);; esac
 p -c "drop database if exists shop with (force)" -c "create database shop template tpl strategy file_copy" -c "alter database shop set random_page_cost=$2"
 docker run -d --name r-app --network bnet --cpuset-cpus 0-1 --memory 1g -e PORT=3000 -e SECRET_KEY_BASE=$(openssl rand -hex 32) -e DATABASE_URL="postgres://postgres:$PW@r-pg:5432/shop" "${E[@]}" b-$1 >/dev/null
 docker exec r-load sh -c 'for i in $(seq 1 600); do curl -sf -m 1 -o /dev/null http://r-app:3000/products/1 && exit 0; sleep 0.05; done; exit 1' || { echo "$1 が起動しません" >&2; docker logs --tail 20 r-app >&2; exit 1; }; }
echo -e "round\tapp\trandom_page_cost\tscenario\trps\tp99\terrors"
for R in 1 2 3; do for A in rails spinel go; do for C in 4 1.1; do
 app $A $C; load mixed 10 >/dev/null; V=$(load mixed 10) || exit 1; echo -e "$R\t$A\t$C\tmixed\t$V"
 app $A $C; docker exec r-pg psql -v ON_ERROR_STOP=1 -U postgres -d shop -q -c "insert into orders(customer_id,status,total_cents,ordered_on) select 1+i%10000,'pending',1000,'2026-12-13' from generate_series(1,30000) i" -c "vacuum analyze"; load list 5 >/dev/null; V=$(load list 8) || exit 1; echo -e "$R\t$A\t$C\tlist+30000\t$V"
done; done; done
