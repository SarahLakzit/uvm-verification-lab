# UVM-Style Verification Lab — industry testbench methodology on free tools

**Project 13 in my AI-chip portfolio.**

UVM (Universal Verification Methodology) is how the chip industry
organizes testbenches. Full UVM needs a commercial simulator (VCS, Questa,
Xcelium) — but the *methodology* is knowledge, and this project proves it
on free Verilator: a complete class-based verification environment for the
4×4 systolic INT8 matrix engine from my
[mini-npu](https://github.com/SarahLakzit/mini-npu) family, built from the
five components every UVM testbench has.

**15/15 automated tests pass**: 6 directed corner transactions + 200
constrained-random transactions per run, every one of 3,296 output
elements scoreboarded against a software golden model, 100% functional
coverage bin closure — and a fault-injection mode that proves the
scoreboard actually catches errors.

## The five UVM ideas, implemented as classes

| UVM concept | This project | What it does |
|---|---|---|
| `uvm_sequence_item` | `MatmulTxn` | One stimulus unit: K, A/B matrices, golden answers |
| `uvm_driver` | `Driver` | Turns a transaction into pin-level skewed streams |
| `uvm_monitor` | `Monitor` | Observes DUT outputs (has a fault-injection hook) |
| `uvm_scoreboard` | `Scoreboard` | Compares every output element vs golden, counts errors |
| `covergroup` | `Coverage` | Bins: K distribution, sign mix, INT8 extremes, zero txn |

`tb_top.sv` plays the `uvm_test`/`uvm_env`: build, drive, monitor, check,
cover, report — the same phases, spelled out. See
[docs/uvm_mapping.md](docs/uvm_mapping.md) for the full concept mapping
and what real UVM adds on top (sequences, TLM ports, the factory,
register layer).

## Constrained random, honestly

UVM writes `constraint` blocks solved by the simulator. This project
applies the same rules by construction: K uniform in [1,16], values
uniform in signed INT8, corner values (−128, 127) forced with probability
1/8 — so rare extremes are *guaranteed* to appear, not left to luck. The
coverage class then proves every bin was hit, including all-positive,
all-negative, mixed-sign, extreme-value, and all-zero stimuli.

## The test that matters most: fault injection

A scoreboard that never fails is not evidence — it might just not be
checking. Run with `+CORRUPT` and the monitor flips one output bit in
every transaction; the scoreboard **must** catch all of them:

```
$ make corrupt
SCOREBOARD ERROR [identity] acc[0][0]: got 0 want 1
SCOREBOARD ERROR [all-zeros] acc[0][0]: got 1 want 0
...
UVM_LITE_RESULT: PASS (corruption correctly caught: 16 errors)
```

This is the difference between "tests exist" and "tests verify."

## Reproduce

Verilator 5 (`brew install verilator`) and Python 3.10+. Nothing else.

```bash
make test      # 15 automated checks (build, run, coverage, determinism,
               # fault injection, lint)
make run       # one full verification run, human-readable output
make corrupt   # fault injection: watch the scoreboard catch errors
```

## Repository layout

```
dut/                       the device under test (4x4 systolic array)
tb/uvmlite_pkg.sv          the five class-based components
tb/tb_top.sv               the test/env module (phases, sequences)
verification/test_p13.py   15 automated methodology tests
docs/uvm_mapping.md        every UVM concept mapped, with what full UVM adds
```

## Honest limitations

- This is **UVM methodology**, not the Accellera UVM library: no factory,
  no TLM ports, no register layer, no phases-with-timeouts. Those are
  library machinery; the verification thinking is identical and is what
  interviews probe.
- Verilator has no covergroup syntax, so bins are counted by hand — the
  coverage *report* is the deliverable either way.
- One DUT, one protocol (the systolic stream contract). A real UVM env
  would add agents per interface; the structure here scales the same way.
- Simulation only; no synthesis/timing claims (that flow lives in
  Project 1's physical-design work).

## Family

[mini-npu](https://github.com/SarahLakzit/mini-npu) ·
[mini-npu-proof](https://github.com/SarahLakzit/mini-npu-proof) ·
[npu-generator](https://github.com/SarahLakzit/npu-generator) ·
[mini-npu-soc](https://github.com/SarahLakzit/mini-npu-soc)

## License

MIT
