#!/bin/sh
# 固定の計算にかかる時間（ms）。負荷生成用の2コアで測る
s=$(date +%s%N); i=0; while [ $i -lt 300000 ]; do i=$((i+1)); done; e=$(date +%s%N); echo $(((e-s)/1000000))
