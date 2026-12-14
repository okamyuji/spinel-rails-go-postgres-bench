# perf reportの出力から、RubyのVM、JITの機械語、GC、そのほかの割合を出す
import collections, re, sys
d = collections.Counter()
for l in open(sys.argv[1]):
    m = re.match(r'\s*([\d.]+)%\s+(.*?)\s{2,}(\S+(?: \S+)*?)\s+\[(.)\]\s+(.*)', l)
    if not m or m[2].startswith('swapper'):
        continue
    dso, sym = m[3], m[5]
    if re.search(r'perf-\d+\.map|JIT|anon', dso):
        k = 'jit'
    elif 'kernel' in dso or 'vdso' in dso:
        k = 'kernel'
    elif 'libruby' not in dso:
        k = 'libraries'
    elif re.search(r'gc|sweep|mark|newobj|obj_free|heap|malloc|xfree', sym):
        k = 'gc_alloc'
    elif re.search(r'^vm_|rb_vm|_ec$|callable|invoke|yield|cfp|yjit|iseq', sym):
        k = 'vm'
    else:
        k = 'ruby_c_runtime'
    d[k] += float(m[1])
t = sum(d.values())
if not t:
    sys.exit('perfの出力を読めませんでした')
print(' '.join(f'{k}={100 * v / t:.1f}%' for k, v in d.most_common()))
