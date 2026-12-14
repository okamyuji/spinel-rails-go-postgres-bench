import pathlib, re, shutil, subprocess, sys, tempfile, unittest

HERE = pathlib.Path(__file__).parent


def run(script, *args, text=None):
    """textを一時ファイルに書き、スクリプトの最後の引数に渡す"""
    with tempfile.TemporaryDirectory() as d:
        f = pathlib.Path(d, "in")
        f.write_text(text)
        return subprocess.run([sys.executable, "-I", HERE / script, *args, f], capture_output=True, text=True)


INCLUSIVE = """    80.00%     0.10%  [.] sp_Main_s_dispatch_request
    40.00%     0.10%  [.] sp_ProductsController_show
    30.00%     0.10%  [.] sp_Db_s_step_p
{extra}     8.00%     0.10%  [.] sp_stw_collect
"""


class Stages(unittest.TestCase):
    def stages(self, inclusive, idle="    10.00%  swapper\n", us="90"):
        return run("stages.py", "sp_ProductsController_show", us, text=f"{idle}    90.00%  blog\n=====\n{inclusive}")

    def test_splits_request_time_without_idle(self):
        r = self.stages(INCLUSIVE.format(extra="    20.00%     0.10%  [.] sp_PgConn_named_for\n"))
        self.assertEqual(r.stdout.split(), ["10.0", "40.0", "10.0", "10.0", "20.0", "8.0"])

    def test_missing_parse_stage_counts_as_zero(self):
        r = self.stages(INCLUSIVE.format(extra=""))
        self.assertEqual(r.stdout.split(), ["10.0", "40.0", "10.0", "30.0", "0.0", "8.0"])

    def test_no_idle_line_uses_the_whole_profile(self):
        r = self.stages(INCLUSIVE.format(extra=""), idle="", us="100")
        self.assertEqual(r.stdout.split(), ["20.0", "40.0", "10.0", "30.0", "0.0", "8.0"])

    def test_fails_when_a_stage_symbol_is_missing(self):
        r = self.stages("    80.00%     0.10%  [.] sp_Main_s_dispatch_request\n")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("sp_ProductsController_show", r.stderr)


    def test_first_line_wins_when_a_symbol_appears_twice(self):
        r = self.stages(INCLUSIVE.format(extra="     5.00%     0.10%  [.] sp_Db_s_step_p\n"))
        self.assertEqual(r.stdout.split(), ["10.0", "40.0", "10.0", "30.0", "0.0", "8.0"])


class Medians(unittest.TestCase):
    HEAD = "round\tconfig\tscenario\trps\tp50\tp99\terrors\tapp_us\tapp_user_us\tapp_sys_us\tapp_cores\tpg_us\tmem_peak\n"

    def test_median_and_range_per_config(self):
        rows = "".join(f"{i}\tb-x gc16MB\tmixed\t{v}\t1\t2\t{i}\t{v / 10}\t1\t3\t1.5\t4\t1048576\n" for i, v in enumerate([100, 600, 200]))
        out = run("medians.py", text=self.HEAD + rows).stdout.splitlines()
        self.assertEqual(out[1], "mixed b-x+gc16MB 3 200 [100-600] 2.0 3 20.0 3.0 1.5 4.0 1")

    def test_header_only_input_prints_only_the_header(self):
        self.assertEqual(len(run("medians.py", text=self.HEAD).stdout.splitlines()), 1)


class RailsProfile(unittest.TestCase):
    def test_classifies_by_library_and_symbol(self):
        r = run("rails_profile.py", text="\n".join([
            "    50.00%  swapper          [kernel.kallsyms]  [k] cpuidle_idle_call",
            "    10.00%  puma srv tp 001  perf-9.map         [.] 0x0000000000001000",
            "    10.00%  puma srv tp 001  libruby.so.4.0.10  [.] vm_call0_body",
            "    10.00%  puma srv tp 001  libruby.so.4.0.10  [.] gc_sweep_step",
            "     5.00%  puma srv tp 001  libruby.so.4.0.10  [.] rb_hash_aref",
            "     5.00%  puma srv tp 001  libpq-ruby-pg.so.1 [.] PQgetvalue",
            "    10.00%  puma srv tp 001  [kernel.kallsyms]  [k] el0_svc",
        ]))
        got = dict(re.findall(r"(\w+)=([\d.]+)%", r.stdout))
        self.assertEqual(got, {"jit": "20.0", "vm": "20.0", "gc_alloc": "20.0", "kernel": "20.0", "ruby_c_runtime": "10.0", "libraries": "10.0"})

    def test_classifies_each_symbol_family(self):
        cases = {
            "gc_alloc": ["rb_gc_start", "sweep", "mark_children", "newobj_of", "obj_free", "heap_page", "malloc", "ruby_xfree"],
            "vm": ["vm_exec", "rb_vm_call", "rb_call_ec", "callable_entry", "invoke_block", "rb_yield", "push_cfp", "yjit_entry", "iseq_check"],
            "ruby_c_runtime": ["rb_hash_aref", "rb_ec_error", "xvm_f"],
        }
        for want, symbols in cases.items():
            for s in symbols:
                with self.subTest(s):
                    r = run("rails_profile.py", text=f"    10.00%  puma srv tp 001  libruby.so.4.0.10  [.] {s}\n")
                    self.assertEqual(r.stdout.strip(), f"{want}=100.0%")

    def test_classifies_each_library_family(self):
        for lib, want in {"perf-9.map": "jit", "[JIT] tid 9": "jit", "//anon": "jit", "[kernel.kallsyms]": "kernel", "[vdso]": "kernel", "libc.so.6": "libraries"}.items():
            with self.subTest(lib):
                r = run("rails_profile.py", text=f"    10.00%  puma srv tp 001  {lib}  [.] f\n")
                self.assertEqual(r.stdout.strip(), f"{want}=100.0%")

    def test_fails_on_unreadable_profile(self):
        self.assertNotEqual(run("rails_profile.py", text="no samples\n").returncode, 0)


class BindParams(unittest.TestCase):
    DB = """module Db
  def self.prepare_marked(marked)
    prepare_plain(ActiveRecord::Relation.inline_sql(marked))
  end
end
"""
    MODEL = """Db.prepare("SELECT * FROM t WHERE id = " + Db.escape_int(@id) + " LIMIT 1")
_hydrate_all("SELECT * FROM t WHERE id IN (" + Db.escape_int_list(ids) + ")")
Db.exec("DELETE FROM t WHERE id = " + Db.escape_int(@id))
"""

    def patch(self, db, model):
        with tempfile.TemporaryDirectory() as d:
            root = pathlib.Path(d)
            (root / "runtime").mkdir()
            (root / "app/models").mkdir(parents=True)
            (root / "runtime/db.rb").write_text(db)
            (root / "app/models/t.rb").write_text(model)
            r = subprocess.run([sys.executable, "-I", HERE / "bind_params.py", d], capture_output=True, text=True)
            return r, (root / "runtime/db.rb").read_text(), (root / "app/models/t.rb").read_text()

    def test_marks_values_only_in_selects(self):
        r, _, model = self.patch(self.DB, self.MODEL)
        self.assertEqual(r.stdout, "patched 2\n")
        self.assertEqual(model.splitlines(), [
            r'Db.prepare("SELECT * FROM t WHERE id = " + "\x01" + Db.escape_int(@id) + "\x02" + " LIMIT 1")',
            '_hydrate_all("SELECT * FROM t WHERE id = ANY(" + Db.mark_int_array(ids) + ")")',
            'Db.exec("DELETE FROM t WHERE id = " + Db.escape_int(@id))',
        ])

    def test_fails_when_the_generated_code_has_changed(self):
        self.assertNotEqual(self.patch("module Db\nend\n", self.MODEL)[0].returncode, 0)
        self.assertNotEqual(self.patch(self.DB, "\n")[0].returncode, 0)

    @unittest.skipUnless(shutil.which("ruby"), "rubyがない")
    def test_patched_driver_sends_values_separately(self):
        _, db, _ = self.patch(self.DB, self.MODEL)
        # lift_bindsは [?つきのSQL, 値を埋めたSQL, 種類, 値, 種類, 値, ...] を返す
        stub = """
module ActiveRecord; module Relation; def self.lift_binds(m); m; end; end; end
class Conn
  def qc_lookup(key); puts "lookup #{key}"; key == "cached" ? 3 : 0; end
  def open_stmt(sql, named); puts "open #{sql} #{named}"; 7; end
  def stmt(h); puts "stmt #{h}"; self; end
  def bind(i, v); puts "#{i}=#{v}"; end
end
module Db
  def self.current_conn; Conn.new; end
  def self.record_query(sql); puts "record #{sql}"; end
  def self.prepare_plain(sql); puts "plain #{sql}"; 9; end
end
puts Db.prepare_marked(["a = ? AND b = ?", "a = 5 AND b = 'x'", "i", "5", "s", "x"])
puts Db.prepare_marked(["a = ?", "cached", "i", "5"])
puts Db.prepare_marked(["c = '?' AND a = ?", "c = '?' AND a = 5", "i", "5"])
puts Db.prepare_marked(["SELECT 1", "SELECT 1"])
puts Db.mark_int_array([3, 4]).bytes.join(" ")
"""
        r = subprocess.run(["ruby", "-e", db + stub], capture_output=True, text=True)
        self.assertEqual(r.stdout.splitlines(), [
            "lookup a = 5 AND b = 'x'", "record a = $1 AND b = $2", "open a = $1 AND b = $2 true", "stmt 7", "1=5", "2=x", "7",
            "lookup cached", "3",
            "plain c = '?' AND a = 5", "9",
            "plain SELECT 1", "9",
            " ".join(str(b) for b in b"\x01'{3,4}'\x02"),
        ], r.stderr)


if __name__ == "__main__":
    unittest.main()
