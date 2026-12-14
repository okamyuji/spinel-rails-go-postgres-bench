import pathlib, re, subprocess, sys, tempfile, unittest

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


class Medians(unittest.TestCase):
    HEAD = "round\tconfig\tscenario\trps\tp50\tp99\terrors\tapp_us\tapp_user_us\tapp_sys_us\tapp_cores\tpg_us\tmem_peak\n"

    def test_median_and_range_per_config(self):
        rows = "".join(f"{i}\tb-x gc16MB\tmixed\t{v}\t1\t2\t0\t{v / 10}\t1\t3\t1.5\t4\t1048576\n" for i, v in enumerate([100, 300, 200]))
        out = run("medians.py", text=self.HEAD + rows).stdout.splitlines()
        self.assertEqual(out[1], "mixed b-x+gc16MB 3 200 [100-300] 2.0 20.0 3.0 1.5 4.0 1")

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

    def test_fails_on_unreadable_profile(self):
        self.assertNotEqual(run("rails_profile.py", text="no samples\n").returncode, 0)


if __name__ == "__main__":
    unittest.main()
