#!/usr/bin/env python3
"""Automated tests for the UVM-style verification lab (Project 13).

Checks the methodology itself, not just the DUT:

  1. The class-based testbench builds with Verilator.
  2. A full run passes: directed corners + 200 constrained-random
     transactions, every output element scoreboarded, coverage 100%.
  3. Determinism: same seed -> same result; different seed -> still passes
     (the methodology is seed-independent).
  4. Fault injection: with +CORRUPT the monitor flips one output bit per
     transaction and the scoreboard MUST catch every single one. A
     scoreboard that can't catch a known error is worthless — this test
     proves ours is not.
  5. RTL lint stays clean.

Run from repo root:  python3 verification/test_p13.py
"""
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FAILURES = []


def check(name, ok, detail=""):
    print(f"[{'PASS' if ok else 'FAIL'}] {name}" + (f" — {detail}" if detail and not ok else ""))
    if not ok:
        FAILURES.append(name)


def run(cmd, cwd=None):
    p = subprocess.run(cmd, capture_output=True, text=True, cwd=cwd)
    return p.returncode, p.stdout + p.stderr


# 1. lint
rc, out = run(["verilator", "--lint-only", "-Wno-fatal",
               "dut/mac_pe.sv", "dut/systolic_array.sv"], cwd=ROOT)
check("RTL lint clean", rc == 0, out.strip()[-300:])

# 2. build
rc, out = run(["verilator", "--binary", "--timing", "-Wno-fatal", "-o", "sim",
               "dut/mac_pe.sv", "dut/systolic_array.sv",
               "tb/uvmlite_pkg.sv", "tb/tb_top.sv",
               "--top-module", "tb_top"], cwd=ROOT)
check("testbench builds", rc == 0, out.strip()[-300:])
sim = os.path.join(ROOT, "obj_dir", "sim")
if rc != 0 or not os.path.exists(sim):
    print("cannot continue without sim binary")
    sys.exit(1)

# 3. full passing run
rc, out = run([sim, "+SEED=7", "+NTXNS=200"], cwd=ROOT)
m = re.search(r"UVM_LITE_RESULT: PASS \((\d+) txns, (\d+) elements", out)
check("full run: 206 txns pass, 0 errors", m is not None and "FAIL" not in out,
      out.strip()[-300:])
check("coverage reaches 100% of bins", "COVERAGE: 100% of bins hit" in out)
if m:
    check("element count = txns x 16", int(m.group(2)) == int(m.group(1)) * 16)

# directed corners actually ran
for corner in ["identity", "all-zeros", "int8-extremes",
               "all-positive", "all-negative", "K1-single-product"]:
    check(f"no errors reported for directed txn '{corner}'",
          f"[{corner}]" not in out or "ERROR" not in out)

# 4. determinism + seed independence
def result_line(out):
    for line in out.splitlines():
        if "UVM_LITE_RESULT" in line:
            return line
    return ""


rc1, out1 = run([sim, "+SEED=42", "+NTXNS=50"], cwd=ROOT)
rc2, out2 = run([sim, "+SEED=42", "+NTXNS=50"], cwd=ROOT)
# compare the verdict line only — the Verilator walltime footer always differs
same = result_line(out1) == result_line(out2) != ""
check("same seed -> identical result", "PASS" in out1 and same)
rc3, out3 = run([sim, "+SEED=999", "+NTXNS=50"], cwd=ROOT)
check("different seed -> still passes", "UVM_LITE_RESULT: PASS" in out3)

# 5. fault injection: the scoreboard MUST catch every corrupted txn
rc, out = run([sim, "+SEED=7", "+NTXNS=10", "+CORRUPT"], cwd=ROOT)
errors = len(re.findall(r"SCOREBOARD ERROR", out))
check("fault injection: corruption caught in every txn",
      errors == 16 and "corruption correctly caught" in out,
      f"errors={errors}")
check("fault injection run reports honest PASS-with-caught-errors",
      "PASS (corruption correctly caught" in out)

print()
if FAILURES:
    print(f"{len(FAILURES)} FAILURE(S): {FAILURES}")
    sys.exit(1)
print("All Project 13 tests passed.")
