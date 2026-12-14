#!/bin/bash
# 1件のリクエストの時間を段階ごとに分ける。usage: profile.sh <出力先のTSV>
# gcの列は全スレッドを止めた回収の時間で、ほかの列の内数
OUT=$(cd "$(dirname "$1")" && pwd)/$(basename "$1") || exit 1
cd "$(dirname "$0")"; . ./lib.sh; loadup; clean; T=$(mktemp -d)
echo -e "round\tconfig\tscenario\tapp_us\thttp\tframework\tcontroller_model\tdriver\tparse_close\tgc" > "$OUT"
for r in 1 2 3; do for v in base bind; do up b-spinel-$v-prof; run mixed 5 >/dev/null
 for s in product:sp_ProductsController_show detail:sp_OrdersController_show list:sp_OrdersController_index; do sc=${s%:*}
  us=$(meas x $sc 5 | cut -f7) || exit 1; run $sc 12 >/dev/null & sleep 3
  docker run --rm --privileged --pid=container:b-app b-perf sh -c "perf record -q -e cpu-clock -F 1999 -a -C 0,1 -g -o /tmp/d -- sleep 6 >/dev/null 2>&1
   perf report -i /tmp/d --no-children --sort comm --stdio -g none 2>/dev/null | grep -v '^#'; echo =====
   perf report -i /tmp/d --children --sort sym --stdio -g none 2>/dev/null | grep -v '^#'" > $T/p; wait
  x=$(python3 -I stages.py ${s#*:} $us $T/p) || exit 1
  echo -e "$r\t$v\t$sc\t$us\t$x" | tee -a "$OUT"
 done; done; done
rm -r "$T"; docker rm -f b-app b-load >/dev/null
