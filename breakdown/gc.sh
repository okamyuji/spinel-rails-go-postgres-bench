#!/bin/bash
# 一覧の負荷をかけている間のGCの回数と停止時間を、しきい値の既定と16MBで比べる。usage: gc.sh <出力先>
OUT=$(cd "$(dirname "$1")" && pwd)/$(basename "$1") || exit 1
cd "$(dirname "$0")"; . ./lib.sh; loadup; clean; : > "$OUT"
for c in default 16384; do a=(); [ $c = default ] || a=(-e SPINEL_GC_THRESHOLD_KB=$c)
 up b-spinel-bind -e SPINEL_GC_STATS=1 "${a[@]}"; run list 12 >/dev/null || exit 1
 # 統計は起動からの累計なので、負荷中の2点の差から1秒あたりの値を出す
 docker logs b-app 2>&1 | grep '^\[gc\]' | tail -8 | sed '$d' | perl -ne 'm/(\d+) collections .* in ([\d.]+)s of ([\d.]+)s/ or next; push @r,[$1,$2,$3]; END{@r>1 or die "GCの統計が足りません\n"; my($a,$b)=@r[0,-1]; my $t=$b->[2]-$a->[2]; printf "threshold=%s collections_per_s=%.0f stopped=%.1f%% window=%.0fs\n",$ENV{C},($b->[0]-$a->[0])/$t,100*($b->[1]-$a->[1])/$t,$t}' | sed "s/threshold=/threshold=$c/" >> "$OUT" || exit 1
done
docker rm -f b-app b-load >/dev/null; cat "$OUT"
