# spinel-rails-go-postgres-bench

同じ受注APIをRails、RoundHouse+Spinel（Railsのソースを変換したネイティブのバイナリ）、Goで動かし、PostgreSQLにつないで比べるベンチマークです。

| パス | 役割 |
|---|---|
| `rails/` | Rails版のAPI。RoundHouse+Spinel版もこのソースから作る |
| `go/` | Go版のAPI（net/httpとpgx） |
| `docker/` | 各実装と負荷生成ツール（wrk）のDockerfile |
| `setup.sh` | RoundHouseとSpinelを固定したコミットで取得してイメージをビルドし、PostgreSQLにデータを入れる。PostgreSQLドライバのspinel-pgだけはタグ`v0.2.0`で取得する |
| `up.sh` | 指定した構成（`rails`、`spinel`、`spinel-gc`、`spinel-bind`、`spinel-bind-gc`、`go`）を1つ起動する。`spinel-gc`はGCのしきい値だけを16MBにした構成、`spinel-bind`はSQLの値を`$1`で渡すように直した版、`spinel-bind-gc`は両方を入れた構成 |
| `parity.sh` | 応答を比べるためにJSONを取り出す（3実装の出力が同じなら一致） |
| `bench.sh`、`load.lua` | 負荷をかけて結果を`results/`に書く。`./bench.sh spinel spinel-gc`のように構成を選べる |
| `startup.sh`、`plan_mode.sh` | 起動時間、`plan_cache_mode`の影響を測る |
| `random_page_cost.sh` | `random_page_cost`の影響を実装ごとに作りたてのDBで測る |
| `cal.sh` | CPUの速さを確かめる固定の計算。`bench.sh`が各回の前後に実行する |
| `agg.py`、`charts.py` | 結果の集計とグラフの作成 |
| `breakdown/` | SQLの渡し方を直したバイナリを作り、SpinelとGoの処理件数の差の内訳を測る |
| `results/20261214-180953/` | 5つの構成の比較に使う計測結果 |
| `results/20261214-201816-gc-only/` | 変換しただけのバイナリと、GCのしきい値だけを変えた構成の比較 |
| `results/20261213-224955/` | 修正前の3実装の計測結果。`random_page_cost`、ワーカー数、SQLの回数の記録もここにある |
| `results/`の`-breakdown`で終わるディレクトリ | `breakdown/run.sh`の結果 |
| `results/`のほかのディレクトリ | 測り直す前の計測結果と、その問題の説明 |

## 使い方

CPUを8コア以上割り当てたDocker、cargo、git、openssl、perl、python3、uvが必要です。グラフの日本語にはmacOSのHiragino Sansを使います。

スクリプトは`b-app`、`b-pg`、`b-load`、`r-app`、`r-pg`、`r-load`という名前のDockerコンテナを作り直します。同じ名前のコンテナは削除されるので注意してください。

```sh
./setup.sh
./breakdown/setup.sh
./up.sh rails && docker run --rm -i --network bnet b-wrk bash -s < parity.sh
./bench.sh
./startup.sh > results/<日時>/startup.tsv   # bench.shで構成を選んだときは同じ引数を渡す
python3 agg.py results/<日時>/results.tsv
uv run --with matplotlib charts.py results/<日時> <出力先>
```

`spinel-bind`は効果を確かめるための実験です。RoundHouseが変換したコードを`breakdown/bind_params.py`で書き換えたもので、RoundHouse本体には入っていません。応答の一致を確かめたのは`parity.sh`の操作だけです。

処理件数の差の内訳は`./breakdown/run.sh`で測ります。perfを使うため特権付きのコンテナが起動する点に注意してください。

3実装の応答は計測で使う正常な入力でだけ一致します。範囲外のページ番号や型の違う値を送ったときの応答は実装ごとに違います。

## ライセンス

MIT
