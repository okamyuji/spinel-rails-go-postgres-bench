# perfの「呼び出し先を含む割合」から、1件のリクエストの時間を段階ごとに分ける
import re, sys
action, app_us, path = sys.argv[1], float(sys.argv[2]), sys.argv[3]
inc, idle, part = {}, 0.0, 'self'
for l in open(path):
    if l.startswith('=====') or not l.strip():
        part = 'inc' if l.startswith('=====') else part
        continue
    if part == 'self':
        m = re.match(r'\s*([\d.]+)%\s+swapper', l)
        idle += float(m[1]) if m else 0
    else:
        m = re.match(r'\s*([\d.]+)%\s+[\d.]+%\s+\[.\]\s+(\S+)', l)
        if m:
            inc.setdefault(m[2], float(m[1]))
g = lambda k: inc.get(k, 0.0)
need = ['sp_Main_s_dispatch_request', action, 'sp_Db_s_step_p']
for k in need:
    if k not in inc:
        sys.exit(f'{k} がプロファイルに見つかりません')
disp, act, db = (g(k) for k in need)
extra = g('sp_PgConn_named_for')
us = lambda p: p / (100 - idle) * app_us
print('\t'.join(f'{us(x):.1f}' for x in (100 - idle - disp, disp - act, act - db, db - extra, extra, g('sp_stw_collect'))))
