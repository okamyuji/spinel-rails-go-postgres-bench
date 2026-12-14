#!/bin/bash
cd "$(dirname "$0")"; D=results/$(date +%Y%m%d-%H%M%S); mkdir -p $D; OUT=$D/results.tsv
q(){ docker exec b-pg psql -U postgres -d shop -qAtc "$1"; }
clean(){ q "DELETE FROM order_items WHERE order_id>200000"; q "DELETE FROM orders WHERE id>200000"; q "VACUUM ANALYZE"; q "CHECKPOINT"; }
# 固定の計算にかかる時間（ms）。Mac側のCPUが遅い時間帯を見つけるために、各回の前後で測る
cal(){ docker exec b-load sh /cal.sh; }
settle(){ for _ in $(seq 1 60); do C1=$(cal); [ "$C1" -le $((BASE*115/100)) ] && return; sleep 5; done; }
cpu(){ docker exec $1 cat /sys/fs/cgroup/cpu.stat | awk '/^usage_usec/{print $2}'; }
load(){ docker exec -e SC=$1 b-load wrk -t2 -c$2 -d$3s --timeout 10s -s /load.lua http://b-app:3000 2>&1; }
docker rm -f b-load >/dev/null 2>&1; docker run -d --name b-load --network bnet --cpuset-cpus 6-7 b-wrk sleep infinity >/dev/null; docker exec -i b-load sh -c 'cat > /load.lua' < load.lua; docker exec -i b-load sh -c 'cat > /cal.sh' < cal.sh
BASE=$(for _ in 1 2 3 4 5 6 7 8 9 10; do cal; done | sort -n | head -1)
[ -f $OUT ] || echo -e "round\tapp\tscenario\tconns\treqs\trps\tp50\tp95\tp99\terrors\tapp_cpu\tpg_cpu\tload_cpu\tsql_per_req\tcal_before\tcal_after" > $OUT
R=0
# 引数で構成を選べる。例 ./bench.sh spinel spinel-gc
if [ $# -gt 0 ]; then
  REV=$(printf '%s\n' "$@" | perl -e 'print join " ", reverse map {chomp; $_} <>')
  ORDERS=("$*" "$REV" "$*" "$REV" "$*")
else
  ORDERS=("rails spinel spinel-bind spinel-bind-gc go" "spinel-bind go rails spinel-bind-gc spinel" "go spinel-bind-gc spinel rails spinel-bind" "spinel rails go spinel-bind spinel-bind-gc" "spinel-bind-gc spinel-bind go spinel rails")
fi
for ORDER in "${ORDERS[@]}"; do R=$((R+1)); for A in $ORDER; do
  clean; ./up.sh $A || exit 1
  echo -e "$R\t$A\tidle\t$(docker exec b-app cat /sys/fs/cgroup/memory.current)\t$(docker exec b-app cat /sys/fs/cgroup/memory.stat | awk '/^anon /{print $2}')" >> $D/mem.tsv
  load mixed 32 20 >/dev/null
  for S in product:32 detail:32 list:32 create:32 report:32 mixed:32 mixed:2; do SC=${S%:*}; C=${S#*:}; clean
    load $SC $C 3 >/dev/null; settle; q "select pg_stat_statements_reset()" >/dev/null
    a=$(cpu b-app); p=$(cpu b-pg); l=$(cpu b-load); t0=$(perl -MTime::HiRes=time -e 'print time'); RES=$(load $SC $C 10 | awk '/^RES/{print $2"\t"$3"\t"$4"\t"$5"\t"$6"\t"$7; n=$2}')
    [ -n "$RES" ] || { echo "$A $SC の計測に失敗しました" >&2; exit 1; }
    a2=$(cpu b-app); p2=$(cpu b-pg); l2=$(cpu b-load); t1=$(perl -MTime::HiRes=time -e 'print time')
    C2=$(cal); calls=$(q "select sum(calls) from pg_stat_statements where query !~ 'pg_stat'")
    U=$(perl -e 'my($a,$b,$c,$d,$e,$f,$t0,$t1,$q,$n)=@ARGV;my $t=($t1-$t0)*1e6;printf "%.2f\t%.2f\t%.2f\t%.1f",($b-$a)/$t,($d-$c)/$t,($f-$e)/$t,$q/$n' $a $a2 $p $p2 $l $l2 $t0 $t1 $calls $(echo "$RES" | cut -f1))
    echo -e "$R\t$A\t$SC\t$C\t$RES\t$U\t$C1\t$C2" >> $OUT
  done
  echo -e "$R\t$A\tloaded\t$(docker exec b-app cat /sys/fs/cgroup/memory.peak)\t$(docker exec b-app cat /sys/fs/cgroup/memory.stat | awk '/^anon /{print $2}')" >> $D/mem.tsv
  docker logs b-app 2>&1 | tail -5 | cut -c1-200 > $D/log-$R-$A.txt
done; done; echo DONE
