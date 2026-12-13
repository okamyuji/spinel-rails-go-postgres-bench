#!/bin/bash
# イメージのビルドとPostgreSQLの準備。cargo、docker、gitが必要
set -euo pipefail
cd "$(dirname "$0")"
ROUNDHOUSE=310b6863984154e2c8b82aaaca3566cafcd1cbdd
SPINEL=2105cef52312b3f63126362f12b241359d58a59f
fetch(){ [ -d .build/$1 ] || { git init -q .build/$1; git -C .build/$1 fetch -q --depth 1 https://github.com/$2 $3; git -C .build/$1 checkout -q FETCH_HEAD; }; }
fetch roundhouse roundhouse-rb/roundhouse $ROUNDHOUSE
fetch spinel matz/spinel $SPINEL
(cd .build/roundhouse && cargo build --release --bin roundhouse)
rm -rf .build/app && .build/roundhouse/target/release/roundhouse --target spinel -o .build/app rails
docker build -t b-go -f docker/Dockerfile.go .
docker build -t b-rails -f docker/Dockerfile.rails .
docker build -t b-wrk -f docker/Dockerfile.wrk docker
docker build -t b-spinel -f docker/Dockerfile.spinel .
[ -f .pw ] || { openssl rand -hex 12 > .pw; chmod 600 .pw; }
[ "${1:-}" = images ] && exit 0
docker network inspect bnet >/dev/null 2>&1 || docker network create bnet
docker rm -f b-pg >/dev/null 2>&1 || true
docker run -d --name b-pg --network bnet --cpuset-cpus 2-5 --shm-size 512m -e POSTGRES_PASSWORD="$(cat .pw)" -e POSTGRES_DB=shop postgres:17 \
  -c shared_buffers=1GB -c max_connections=50 -c max_wal_size=4GB -c random_page_cost=1.1 -c shared_preload_libraries=pg_stat_statements
until docker exec b-pg psql -h 127.0.0.1 -U postgres -d shop -c 'select 1' >/dev/null 2>&1; do sleep 1; done
docker exec -i b-pg psql -q -v ON_ERROR_STOP=1 -U postgres -d shop < seed.sql
docker exec b-pg psql -q -U postgres -d shop -c 'create extension pg_stat_statements'
