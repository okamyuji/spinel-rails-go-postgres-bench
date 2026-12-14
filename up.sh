#!/bin/bash
# usage: up.sh rails|spinel|spinel-bind|spinel-bind-gc|go
PW=$(cat "$(dirname "$0")/.pw"); docker rm -f b-app >/dev/null 2>&1
EXTRA=(); IMAGE=b-${1%-gc}
case $1 in
 rails) EXTRA=(-e WEB_CONCURRENCY=2 -e RAILS_MAX_THREADS=5 -e RAILS_LOG_LEVEL=warn -e SECRET_KEY_BASE=$(openssl rand -hex 32));;
 spinel|spinel-bind|spinel-bind-gc) EXTRA=(-e DATABASE_POOL_SIZE=10 -e RAILS_ENV=production -e SECRET_KEY_BASE=$(openssl rand -hex 32) -e BINDING=0.0.0.0);;
 go) EXTRA=(-e GOMAXPROCS=2);;
esac
[ "$1" = spinel-bind-gc ] && EXTRA+=(-e SPINEL_GC_THRESHOLD_KB=16384)
docker run -d --name b-app --network bnet --cpuset-cpus 0-1 --memory 1g -e PORT=3000 -e DATABASE_URL="postgres://postgres:$PW@b-pg:5432/shop" "${EXTRA[@]}" $IMAGE >/dev/null
docker run --rm --network bnet --cpuset-cpus 6-7 b-wrk sh -c 'for i in $(seq 1 600); do curl -sf -o /dev/null http://b-app:3000/products/1 && exit 0; sleep 0.05; done; exit 1' || { docker logs --tail 20 b-app; exit 1; }
