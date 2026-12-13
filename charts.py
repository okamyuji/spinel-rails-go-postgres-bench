# uv run --with matplotlib charts.py <計測結果のディレクトリ> <出力先>
import csv, statistics as st, sys, collections
import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
plt.rcParams["font.family"] = ["Hiragino Sans"]; plt.rcParams["font.size"] = 11
D, OUT = sys.argv[1:3]
APPS = [("go", "Go", "#4c78a8"), ("rails", "Rails", "#e45756"), ("spinel", "RoundHouse\n+Spinel", "#54a24b")]
rows = collections.defaultdict(list)
for r in csv.DictReader(open(f"{D}/results.tsv"), delimiter="\t"): rows[r["scenario"], r["conns"], r["app"]].append(r)
med = lambda sc, app, k, c="32": st.median(float(r[k]) for r in rows[sc, c, app])
mem = collections.defaultdict(list); start = collections.defaultdict(list)
for l in open(f"{D}/mem.tsv"):
    _, a, s, cur, _ = l.split("\t"); mem[a, s].append(int(cur) / 2**20)
for l in open(f"{D}/startup.tsv"):
    a, v = l.split(); start[a].append(int(v))
def panel(ax, title, vals, fmt):
    b = ax.bar([a[1] for a in APPS], vals, color=[a[2] for a in APPS])
    ax.bar_label(b, [format(v, fmt) for v in vals], padding=2); ax.set_title(title, fontsize=12)
    ax.set_ylim(0, max(vals) * 1.15); ax.spines[["top", "right"]].set_visible(False)
def fig(name, panels, note, cols=2):
    n = -(-len(panels) // cols); f, axs = plt.subplots(n, cols, figsize=(8, 3.7 * n + .2), dpi=150, squeeze=False)
    for ax, p in zip(axs.flat, panels): panel(ax, *p)
    f.tight_layout(rect=(0, .07 / n, 1, 1)); f.text(.5, .03 / n, note, ha="center", fontsize=11, color="#333"); f.savefig(f"{OUT}/{name}.png"); plt.close(f)
    for p in panels: print(name, p[0], [format(v, p[2]) for v in p[1]])
v = lambda sc, k, c="32": [med(sc, a[0], k, c) for a in APPS]
both = "左は棒が高いほど、右は棒が低いほど高性能です"
fig("mixed", [("混在 1秒あたりの処理件数（req/s）", v("mixed", "rps"), ",.0f"), ("混在 遅い側1%の応答時間（p99, ms）", v("mixed", "p99"), ".1f")], both)
S = [("product", "商品1件"), ("detail", "注文の詳細"), ("list", "注文の一覧"), ("create", "注文の作成")]
fig("app-rps", [(f"{t}（req/s）", v(s, "rps"), ",.0f") for s, t in S], "棒が高いほど高性能です（縦軸の目盛りはグラフごとに違います）")
fig("app-p99", [(f"{t}（p99, ms）", v(s, "p99"), ".1f") for s, t in S], "棒が低いほど高性能です（縦軸の目盛りはグラフごとに違います）")
fig("report", [("集計 1秒あたりの処理件数（req/s）", v("report", "rps"), ",.0f"), ("集計 遅い側1%の応答時間（p99, ms）", v("report", "p99"), ".1f")], both)
fig("memory-startup", [("負荷中の最大メモリ（MiB）", [st.median(mem[a[0], "loaded"]) for a in APPS], ".0f"), ("起動から最初の応答まで（ms）", [st.median(start[a[0]]) for a in APPS], ".0f")], "どちらも棒が低いほど高性能です")
per = lambda k: [med("mixed", a[0], k) / med("mixed", a[0], "rps") * 1e6 for a in APPS]
fig("cpu", [("混在 1件あたりのアプリのCPU時間（µs）", per("app_cpu"), ".0f"), ("混在 1件あたりのDBのCPU時間（µs）", per("pg_cpu"), ".0f")], "どちらも棒が低いほど高性能です")
print("比（spinel/rails, go/rails, go/spinel）")
for s in ["product", "detail", "list", "create", "report", "mixed"]:
    g, r, p = v(s, "rps"); print(s, f"{p/r:.2f} {g/r:.2f} {g/p:.2f}", "p99", *(f"{x:.1f}" for x in v(s, "p99")))
print("mixed 同時2", [f"{x:.0f}" for x in v("mixed", "rps", "2")], "p50", v("mixed", "p50", "2"), "p99", v("mixed", "p99", "2"))
