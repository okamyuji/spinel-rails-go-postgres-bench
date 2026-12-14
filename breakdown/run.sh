#!/bin/bash
# 処理件数の差の内訳を測る。結果は ../results/<日時>-breakdown/ に残す
cd "$(dirname "$0")"; . ./lib.sh
D=../results/$(date +%Y%m%d-%H%M%S)-breakdown; mkdir -p $D
H="config\tscenario\trps\tp50\tp99\terrors\tapp_us\tapp_user_us\tapp_sys_us\tapp_cores\tpg_us"
# 途中で止まっても、全SQLをログに出す設定をDBに残さない
trap 'q "alter database shop reset log_min_duration_statement"; docker rm -f b-app b-load >/dev/null 2>&1' EXIT; trap 'exit 130' INT TERM
loadup

echo "応答の一致"; clean
for im in b-go b-spinel b-spinel-bind; do up $im; docker exec -i b-load bash -s < ../parity.sh > $D/parity-$im.txt || exit 1; done
cmp $D/parity-b-go.txt $D/parity-b-spinel.txt && cmp $D/parity-b-go.txt $D/parity-b-spinel-bind.txt || exit 1

echo "同じ計算"
for r in 1 2 3; do
 docker run --rm -i --cpuset-cpus 0-1 b-spinel-build sh -c 'cat > /tmp/b.rb; cd /tmp; spinel b.rb -o b --cc=clang >/dev/null 2>&1 && ./b' < calc.rb | sed 's/^/spinel /' || exit 1
 docker run --rm -i --cpuset-cpus 0-1 golang:1.27-trixie@sha256:0927a69e8e51ee2a7c8a9eebd81faf0dc9b363f3192a7e84f8c9b41635565f3c sh -c 'cat > /tmp/main.go; GOMAXPROCS=2 go run /tmp/main.go' < calc/main.go | sed 's/^/go /' || exit 1
 docker run --rm -i --cpuset-cpus 0-1 --entrypoint sh b-rails -c 'cat > /tmp/b.rb; ruby --yjit /tmp/b.rb' < calc.rb | sed 's/^/yjit /' || exit 1
done > $D/calc.txt

echo "解析の回数"
for im in b-spinel b-spinel-bind b-go b-rails; do
 q "alter database shop set log_min_duration_statement=0"; up $im
 docker exec b-load sh -c 'for i in $(seq 501 530); do curl -s -o /dev/null http://b-app:3000/products/$i; done'
 sleep 1; T=$(date -u +%Y-%m-%dT%H:%M:%SZ); sleep 1
 docker exec b-load sh -c 'for i in $(seq 1 100); do curl -s -o /dev/null http://b-app:3000/products/$i; done'; sleep 1
 docker logs --since $T b-pg 2>&1 | grep -oE 'ms +(parse|bind|execute) ' | awk -v i=$im '{n[$2]++} END{printf "%s parse=%d bind=%d execute=%d\n",i,n["parse"],n["bind"],n["execute"]; exit !n["execute"]}' || { echo "$im のSQLのログを読めませんでした" >&2; exit 1; }
done > $D/parse_count.txt; q "alter database shop reset log_min_duration_statement"

echo "操作別と混在"; echo -e "round\t$H\tmem_peak" > $D/throughput.tsv
for r in 1 2 3; do
 for c in "b-rails" "b-spinel" "b-spinel-unnamed" "b-spinel-bind" "b-spinel-bind SPINEL_GC_THRESHOLD_KB=16384" "b-go"; do set -- $c; clean; up $1 ${2:+-e $2}; run mixed 5 >/dev/null
  : > $D/.t; for s in mixed miss product1 product detail list create; do clean; meas "$1${2:+ gc16MB}" $s 6 >> $D/.t || exit 1; done
  m=$(docker exec b-app cat /sys/fs/cgroup/memory.peak); sed "s/^/$r\t/; s/\$/\t$m/" $D/.t >> $D/throughput.tsv
 done; done; rm -f $D/.t

echo "GCの停止"; ./gc.sh $D/gc.txt || exit 1; loadup
echo "段階別の時間"; ./profile.sh $D/stages.tsv || exit 1; loadup

echo "Railsの関数別"; up b-rails; run mixed 5 >/dev/null
for s in product1 list; do run $s 12 >/dev/null & sleep 3
 docker run --rm --privileged --pid=container:b-app b-perf sh -c "perf record -q -e cpu-clock -F 1999 -a -C 0,1 -o /tmp/d -- sleep 6 >/dev/null 2>&1; perf report -i /tmp/d --no-children --sort comm,dso,sym --stdio -g none 2>/dev/null" | grep -v '^#' | grep -v '^$' > $D/.p || exit 1; wait
 x=$(python3 -I rails_profile.py $D/.p) || exit 1; echo "$s $x"; done > $D/rails_profile.txt; rm -f $D/.p
clean
python3 -I medians.py $D/throughput.tsv > $D/medians.txt || exit 1; cat $D/medians.txt; echo "DONE $D"
