# spinel-rails-go-postgres-bench

同じ受注APIをRails、RoundHouse+Spinel（Railsのソースを変換したネイティブのバイナリ）、Goで動かし、PostgreSQLにつないで比べるベンチマークです。

| パス | 役割 |
|---|---|
| `rails/` | Rails版のAPI。RoundHouse+Spinel版もこのソースから作る |
| `go/` | Go版のAPI（net/httpとpgx） |
| `docker/` | 各実装と負荷生成ツール（wrk）のDockerfile |
| `setup.sh` | 固定したコミットからイメージをビルドし、PostgreSQLにデータを入れる |
| `up.sh` | 指定した実装（`rails`、`spinel`、`go`）を1つ起動する |
| `parity.sh` | 応答を比べるためにJSONを取り出す |
| `bench.sh`、`load.lua` | 負荷をかけて結果を`results/`に書く |
| `startup.sh`、`plan_mode.sh` | 起動時間、`plan_cache_mode`の影響を測る |
| `cal.sh` | CPUの速さを確かめる固定の計算。`bench.sh`が各回の前後に実行する |
| `agg.py`、`charts.py` | 結果の集計とグラフの作成 |
| `results/20261213-224955/` | 比較に使う計測結果 |
| `results/`のほかのディレクトリ | 測り直す前の計測結果と、その問題の説明 |

## 使い方

CPUを8コア以上割り当てたDocker、cargo、gitが必要です。

```sh
./setup.sh
./up.sh rails && docker run --rm -i --network bnet b-wrk bash -s < parity.sh
./bench.sh
python3 agg.py results/<日時>/results.tsv
uv run --with matplotlib charts.py results/<日時> <出力先>
```

起動時間は`bench.sh`のあとに`startup.sh`で測ります。

## ライセンス

MIT
