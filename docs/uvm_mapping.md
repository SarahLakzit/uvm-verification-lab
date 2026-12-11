# Mapping this project to real UVM

This document is the bridge: every concept in this repo, its UVM name,
and what the commercial library adds on top. Read this before an
interview and the UVM vocabulary will feel familiar, because you have
already built the ideas once by hand.

## The component mapping

| This repo | UVM equivalent | Role |
|---|---|---|
| `MatmulTxn` | `uvm_sequence_item` | Carries one stimulus: fields (K, A, B) plus derived data (golden answers). |
| `MatmulTxn.randomize_txn()` | `randomize() with { constraints }` | Controlled randomness. UVM declares constraints and a solver fills values; we apply the same rules by construction (K∈[1,16], INT8 range, 1/8 corner forcing). |
| `Driver.load()` + drive loop in `tb_top` | `uvm_driver` + `seq_item_port` | Pulls transactions and wiggles pins. UVM gets items via TLM from a sequencer; we call the driver directly from the test. |
| `Monitor.sample()` | `uvm_monitor` + analysis port | Passive observer of DUT outputs. UVM broadcasts observations through analysis ports; we pass the monitor object to the scoreboard. |
| `Scoreboard.check()` | `uvm_scoreboard` | Compares observed vs expected, counts errors, survives the whole test. Identical logic. |
| `Coverage` class | `covergroup` / `coverpoint` / `bin` | Functional coverage: *which situations* were exercised. Verilator lacks covergroup syntax, so bins are counted manually — the report is the same artifact. |
| `tb_top` initial block | `uvm_test` + `uvm_env` + phases | Build components → run stimulus → check → report. UVM splits this into build/connect/run/check phases with objection-based timeout; we spell the same order out linearly. |
| directed txns + random loop | `uvm_sequence` / `virtual sequence` | The stimulus program: fixed corners first, then a constrained-random stream. |

## The five questions UVM interviews actually ask

1. **"What is a scoreboard?"** — The checker. It receives observed
   outputs (from monitors) and expected results (from a reference model),
   and counts mismatches. Ours: `Scoreboard.check()` vs `MatmulTxn.golden()`.

2. **"What is constrained random verification?"** — Instead of writing
   every test vector by hand, you declare the *legal space* (K in 1..16,
   INT8 values, corners forced) and let randomness explore it, because
   humans are bad at imagining edge cases. Ours: `randomize_txn()`.

3. **"How do you know you tested enough?"** — Functional coverage. You
   define bins for every situation that must occur (each K range, sign
   mixes, extremes, zeros) and you don't stop until 100% are hit. Ours:
   `Coverage.complete()` gates the PASS.

4. **"How do you know your checker works?"** — Inject a known error and
   watch it get caught. Ours: `make corrupt` flips one bit per
   transaction; the scoreboard must report exactly those.

5. **"Driver vs monitor?"** — The driver *applies* stimulus (active, owns
   the pins); the monitor *observes* (passive, never drives). Mixing them
   up is the classic beginner mistake.

## What full UVM adds (and why it's mostly machinery)

- **The factory** — swap component types without editing code (config
  knobs for the test). Nice at 50k lines; noise at 500.
- **TLM ports** — typed, non-blocking mailboxes between components so
  driver/monitor/scoreboard never call each other directly.
- **Sequences & sequencers** — stimulus as composable, reusable objects
  with arbitration, instead of one loop.
- **Phases with objections** — time-based lifecycle so parallel agents
  agree when the test is over.
- **Register layer (RAL)** — auto-generated access to DUT registers from
  a specification.
- **Commercial simulator features** — covergroup syntax, constraint
  solver, `$cast`, UVM-aware debugging in Verdi.

None of these change the *methodology*: transactions, drivers, monitors,
scoreboards, coverage, fault injection. That methodology is what this
project demonstrates — running on free tools, with every claim backed by
an automated test.

## Honest statement for applications

> "Built a UVM-style class-based verification environment (driver,
> monitor, scoreboard, constrained-random transactions, functional
> coverage, fault injection) for a systolic-array RTL design, running on
> Verilator. Methodology mirrors UVM structure; the commercial library
> itself requires a simulator license."

That sentence is true, verifiable from the repo, and exactly the level of
disclosure employers respect.
