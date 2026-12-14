# PostgreSQL向けの読み出しで、値をSQLに埋め込まず$nで渡すように生成コードを書き換える
import re,glob,sys
root=sys.argv[1]
p=root+'/runtime/db.rb'; s=open(p).read()
old="""  def self.prepare_marked(marked)
    prepare_plain(ActiveRecord::Relation.inline_sql(marked))
  end
"""
assert s.count(old)==1
new='''  def self.prepare_marked(marked)
    binds = ActiveRecord::Relation.lift_binds(marked)
    key = binds[1].to_s
    n = (binds.length - 2) / 2
    pieces = binds[0].to_s.split("?", -1)
    return prepare_plain(key) if n < 1 || pieces.length != n + 1
    sql = pieces[0].to_s
    i = 1
    while i <= n
      sql = sql + "$" + i.to_s + pieces[i].to_s
      i += 1
    end
    conn = current_conn
    hit = conn.qc_lookup(key)
    return hit if hit > 0
    record_query(sql)
    h = conn.open_stmt(sql, true)
    st = conn.stmt(h)
    i = 1
    while i <= n
      st.bind(i, binds[i * 2 + 1].to_s)
      i += 1
    end
    h
  end

  # INの並びを配列1つの値にする。件数が変わってもSQLは同じ形になる
  def self.mark_int_array(ids)
    "\\x01'{" + ids.map { |i| i.to_i.to_s }.join(",") + "}'\\x02"
  end
'''
open(p,'w').write(s.replace(old,new))
t=0
for f in glob.glob(root+'/app/models/*.rb'):
    s=open(f).read(); out=[]
    for l in s.split('\n'):
        if 'Db.prepare("SELECT' in l: l,k=re.subn(r'Db\.escape_int\((@?\w+)\)',r'"\\x01" + Db.escape_int(\1) + "\\x02"',l); t+=k
        if '_hydrate_all("SELECT' in l: l,k=re.subn(r' IN \(" \+ Db\.escape_int_list\((\w+)\)',r' = ANY(" + Db.mark_int_array(\1)',l); t+=k
        out.append(l)
    open(f,'w').write('\n'.join(out))
assert t, '書き換える箇所が見つかりません'
print('patched',t)
