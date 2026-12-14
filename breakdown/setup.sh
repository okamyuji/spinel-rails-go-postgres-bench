#!/bin/bash
# SQLの渡し方を変えたバイナリと計測用のイメージを作る。先に ../setup.sh を実行しておく
set -euo pipefail
cd "$(dirname "$0")"
docker build --target b -t b-spinel-build -f ../docker/Dockerfile.spinel ..
for v in unnamed bind; do docker build -t b-spinel-$v --build-arg VARIANT=$v -f Dockerfile.variant .; done
# 関数名を残したバイナリ。profile.shが使う
for v in base bind; do docker build -t b-spinel-$v-prof --build-arg VARIANT=$v --build-arg FLAGS="-- --profile" -f Dockerfile.variant .; done
docker build -t b-perf -f Dockerfile.perf .
