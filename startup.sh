#!/bin/bash
# コンテナ開始から最初の200応答までの時間（ms）
cd "$(dirname "$0")"; PW=$(cat .pw)
# 引数で構成を選べる。例 ./startup.sh spinel spinel-gc
for A in ${@:-rails spinel spinel-bind spinel-bind-gc go}; do for k in 1 2 3 4 5; do
 docker rm -f b-app >/dev/null 2>&1
 case $A in rails) E=(-e WEB_CONCURRENCY=2 -e RAILS_MAX_THREADS=5 -e RAILS_LOG_LEVEL=warn);; spinel*) E=(-e DATABASE_POOL_SIZE=10 -e RAILS_ENV=production -e BINDING=0.0.0.0);; go) E=(-e GOMAXPROCS=2);; esac
 [[ $A = *-gc ]] && E+=(-e SPINEL_GC_THRESHOLD_KB=16384)
 docker create --name b-app --network bnet --cpuset-cpus 0-1 --memory 1g -e PORT=3000 -e SECRET_KEY_BASE=$(openssl rand -hex 32) -e DATABASE_URL="postgres://postgres:$PW@b-pg:5432/shop" "${E[@]}" b-${A%-gc} >/dev/null
 T=$(mktemp); docker exec b-load sh -c 'for i in $(seq 1 2000); do curl -sf -m 1 -o /dev/null http://b-app:3000/products/1 && { date +%s.%N; exit 0; }; sleep 0.005; done; exit 1' > $T &
 perl -e 'select undef,undef,undef,0.5'; docker start b-app >/dev/null; wait $! || { echo "$A が起動しません" >&2; exit 1; }
 python3 -I -c "import sys,datetime as d;t=d.datetime.fromisoformat(sys.argv[1][:26].rstrip('Z')).replace(tzinfo=d.timezone.utc);print(sys.argv[3],round((float(sys.argv[2])-t.timestamp())*1000),sep='\t')" "$(docker inspect -f '{{.State.StartedAt}}' b-app)" "$(cat $T)" $A; rm -f $T
done; done
