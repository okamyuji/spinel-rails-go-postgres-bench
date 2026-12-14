import csv, statistics, sys
g = {}
for r in csv.DictReader(open(sys.argv[1]), delimiter='\t'):
    g.setdefault((r['scenario'], r['config']), []).append(r)
print('scenario config n rps [min-max] p99 err app_us app_sys_us app_cores pg_us mem_peak_MiB')
for (s, c), rs in g.items():
    m = lambda k: statistics.median(float(r[k]) for r in rs)
    v = [float(r['rps']) for r in rs]
    print(s, c.replace(' ', '+'), len(rs), f"{m('rps'):.0f} [{min(v):.0f}-{max(v):.0f}]", m('p99'), sum(int(r['errors']) for r in rs), m('app_us'), m('app_sys_us'), m('app_cores'), m('pg_us'), f"{m('mem_peak') / 2**20:.0f}")
