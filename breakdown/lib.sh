# 各スクリプトから読み込む。カレントディレクトリは breakdown/
set -o pipefail
PW=$(cat ../.pw)
q(){ docker exec b-pg psql -U postgres -d shop -qAtc "$1"; }
clean(){ q "DELETE FROM order_items WHERE order_id>200000"; q "DELETE FROM orders WHERE id>200000"; q "VACUUM ANALYZE"; q "CHECKPOINT"; }
# up イメージ [dockerの引数...]
up(){ local im=$1 e=(); shift; docker rm -f b-app >/dev/null 2>&1
 case $im in
 b-rails) e=(-e WEB_CONCURRENCY=2 -e RAILS_MAX_THREADS=5 -e RAILS_LOG_LEVEL=warn);;
 b-go) e=(-e GOMAXPROCS=2);;
 *) e=(-e DATABASE_POOL_SIZE=10 -e RAILS_ENV=production -e BINDING=0.0.0.0);; esac
 docker run -d --name b-app --network bnet --cpuset-cpus 0-1 --memory 1g -e PORT=3000 -e SECRET_KEY_BASE="$(openssl rand -hex 32)" -e DATABASE_URL="postgres://postgres:$PW@b-pg:5432/shop" "${e[@]}" "$@" "$im" >/dev/null
 docker exec b-load sh -c 'for i in $(seq 1 600); do curl -sf -o /dev/null http://b-app:3000/products/1 && exit 0; sleep 0.05; done; exit 1' || { docker logs --tail 20 b-app; exit 1; }; }
loadup(){ docker rm -f b-load >/dev/null 2>&1; docker run -d --name b-load --network bnet --cpuset-cpus 6-7 b-wrk sleep infinity >/dev/null
 # product1は同じIDだけを取る。missは存在しないURLなのでerrorsの列に404の件数が出る
 sed 's|^request = f\[sc\]|f.product1 = function() return wrk.format("GET", "/products/1") end\nf.miss = function() return wrk.format("GET", "/nope") end\nrequest = f[sc]|' ../load.lua | docker exec -i b-load sh -c 'cat > /load.lua'; }
st(){ docker exec $1 awk '/^(usage|user|system)_usec/{printf "%s ",$2}' /sys/fs/cgroup/cpu.stat; }
run(){ docker exec -e SC=$1 b-load wrk -t2 -c32 -d$2s --timeout 10s -s /load.lua http://b-app:3000 2>&1; }
# meas ラベル シナリオ 秒数
meas(){ local a b p g r; run $2 3 >/dev/null; a=($(st b-app)); p=($(st b-pg)); r=($(run $2 $3 | grep ^RES)); b=($(st b-app)); g=($(st b-pg))
 [ "${r[1]:-0}" -gt 0 ] || { echo "$1 $2 の計測に失敗しました" >&2; exit 1; }
 perl -e 'my($l,$s,$n,$rps,$p50,$p99,$e,$t,$u,$y,$g,$d)=@ARGV; printf "%s\t%s\t%.0f\t%.2f\t%.2f\t%d\t%.1f\t%.1f\t%.1f\t%.2f\t%.1f\n",$l,$s,$rps,$p50,$p99,$e,$t/$n,$u/$n,$y/$n,$t/($d*1e6),$g/$n' "$1" "$2" ${r[1]} ${r[2]} ${r[3]} ${r[5]} ${r[6]} $((b[0]-a[0])) $((b[1]-a[1])) $((b[2]-a[2])) $((g[0]-p[0])) $3; }
