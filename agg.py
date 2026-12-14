import sys,csv,statistics as s,collections
d=collections.defaultdict(list)
for r in csv.DictReader(open(sys.argv[1]),delimiter='\t'): d[(r['scenario'],r['conns'],r['app'])].append(r)
m=lambda rs,k:s.median(float(x[k]) for x in rs)
print('scenario c app n rps [min-max] p50 p95 p99 err appcpu pgcpu loadcpu sql')
for sc in [('product','32'),('detail','32'),('list','32'),('create','32'),('report','32'),('mixed','32'),('mixed','2')]:
  for a in ('rails','spinel','spinel-bind','spinel-bind-gc','spinel-gc','go'):
    rs=d[sc+(a,)]
    if not rs: continue
    v=[float(x['rps']) for x in rs]
    print(*sc,a,len(rs),round(m(rs,'rps')),f'[{min(v):.0f}-{max(v):.0f}]',*(m(rs,k) for k in ('p50','p95','p99')),sum(int(x['errors']) for x in rs),*(m(rs,k) for k in ('app_cpu','pg_cpu','load_cpu','sql_per_req')))
