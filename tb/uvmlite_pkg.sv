// uvmlite_pkg.sv — a tiny UVM-style verification library (Project 13).
//
// UVM (Universal Verification Methodology) is how industry organizes
// testbenches: TRANSACTIONS carry stimulus, a DRIVER applies them, a
// MONITOR observes outputs, a SCOREBOARD checks correctness, and
// functional COVERAGE proves what was tested. Full UVM needs a
// commercial simulator; this package implements the same five ideas as
// plain SystemVerilog classes that run on free Verilator. The README maps
// every class to its UVM counterpart.
package uvmlite_pkg;

  localparam int R = 4;      // DUT array rows
  localparam int C = 4;      // DUT array cols
  localparam int KMAX = 16;  // max streamed K

  // ---------------------------------------------------------------
  // TRANSACTION — one unit of stimulus (UVM: uvm_sequence_item).
  // Holds a K value and zero-padded A/B matrices, plus the exact golden
  // answer computed in software.
  // ---------------------------------------------------------------
  class MatmulTxn;
    int K;
    string name;
    bit signed [7:0] A [0:R-1][0:KMAX-1];  // row-major, zero-padded
    bit signed [7:0] B [0:KMAX-1][0:C-1];  // row-major, zero-padded

    function new(string n = "txn");
      name = n;
      K = 0;
      foreach (A[i, j]) A[i][j] = 0;
      foreach (B[i, j]) B[i][j] = 0;
    endfunction

    // "Constrained random": UVM would write constraint blocks; we apply
    // the same rules by construction — K in [k_lo, k_hi], values in the
    // signed INT8 range, corners forced with probability ~1/8.
    function void randomize_txn(int unsigned seed, int k_lo, int k_hi);
      int unsigned state;
      state = seed;
      K = k_lo + ($urandom(state) % (k_hi - k_lo + 1));
      for (int i = 0; i < R; i++)
        for (int k = 0; k < K; k++) begin
          A[i][k] = $urandom(state) & 8'hFF;
          if (($urandom(state) % 8) == 0) A[i][k] = -128;  // force corner
        end
      for (int k = 0; k < K; k++)
        for (int j = 0; j < C; j++) begin
          B[k][j] = $urandom(state) & 8'hFF;
          if (($urandom(state) % 8) == 0) B[k][j] = 127;   // force corner
        end
    endfunction

    // Exact golden result for one output element (INT32 accumulation).
    function int golden(int r, int c);
      int acc;
      acc = 0;
      for (int k = 0; k < KMAX; k++)
        acc += int'(A[r][k]) * int'(B[k][c]);
      return acc;
    endfunction
  endclass

  // ---------------------------------------------------------------
  // DRIVER — turns a transaction into pin-level stimulus
  // (UVM: uvm_driver). Pre-computes the skewed streams the DUT
  // contract expects; the testbench module applies them per cycle.
  // ---------------------------------------------------------------
  class Driver;
    bit signed [7:0] a_stream [0:(KMAX+R+C)*R-1];
    bit signed [7:0] b_stream [0:(KMAX+R+C)*C-1];

    function void load(MatmulTxn t);
      int T;
      T = KMAX + R + C;
      for (int cyc = 0; cyc < T; cyc++) begin
        for (int r = 0; r < R; r++) begin
          int k;
          k = cyc - r;  // row skew: row r delayed by r cycles
          a_stream[cyc*R+r] = (k >= 0 && k < KMAX) ? t.A[r][k] : 8'sd0;
        end
        for (int c = 0; c < C; c++) begin
          int k;
          k = cyc - c;  // column skew: col c delayed by c cycles
          b_stream[cyc*C+c] = (k >= 0 && k < KMAX) ? t.B[k][c] : 8'sd0;
        end
      end
    endfunction
  endclass

  // ---------------------------------------------------------------
  // MONITOR — observes DUT outputs (UVM: uvm_monitor).
  // The corrupt flag models a fault-injection hook: when set, it flips
  // one output bit so we can prove the scoreboard really catches errors.
  // ---------------------------------------------------------------
  class Monitor;
    int observed [0:R-1][0:C-1];
    bit corrupt;

    function new();
      corrupt = 0;
    endfunction

    function void sample(int flat [0:R*C-1]);
      for (int r = 0; r < R; r++)
        for (int c = 0; c < C; c++)
          observed[r][c] = flat[r*C+c];
      if (corrupt) observed[0][0] = observed[0][0] ^ 32'h1;
    endfunction
  endclass

  // ---------------------------------------------------------------
  // SCOREBOARD — the checker (UVM: uvm_scoreboard). Compares every
  // observed output element against the transaction's golden answer.
  // ---------------------------------------------------------------
  class Scoreboard;
    int n_checked = 0;
    int n_errors = 0;

    function void check(MatmulTxn t, Monitor m);
      for (int r = 0; r < R; r++)
        for (int c = 0; c < C; c++) begin
          int want;
          want = t.golden(r, c);
          n_checked++;
          if (m.observed[r][c] !== want) begin
            n_errors++;
            $display("SCOREBOARD ERROR [%s] acc[%0d][%0d]: got %0d want %0d",
                     t.name, r, c, m.observed[r][c], want);
          end
        end
    endfunction

    function void report();
      $display("SCOREBOARD: %0d elements checked, %0d errors",
               n_checked, n_errors);
    endfunction
  endclass

  // ---------------------------------------------------------------
  // COVERAGE — functional coverage (UVM: covergroup + coverpoint).
  // Bins are counted by hand; Verilator has no covergroup support, and
  // honest bins beat unsupported syntax.
  // ---------------------------------------------------------------
  class Coverage;
    // K distribution bins: K=1, 2-4, 5-8, 9-15, 16
    int k_bins [0:4];
    int all_pos, all_neg, mixed_sign;
    int saw_extreme;  // any |value| == 128 or 127
    int saw_zero_txn;

    function new();
      foreach (k_bins[i]) k_bins[i] = 0;
      all_pos = 0; all_neg = 0; mixed_sign = 0;
      saw_extreme = 0; saw_zero_txn = 0;
    endfunction

    function void sample(MatmulTxn t);
      int npos, nneg;
      npos = 0; nneg = 0;
      if (t.K == 1) k_bins[0]++;
      else if (t.K <= 4) k_bins[1]++;
      else if (t.K <= 8) k_bins[2]++;
      else if (t.K <= 15) k_bins[3]++;
      else k_bins[4]++;

      for (int i = 0; i < R; i++)
        for (int k = 0; k < t.K; k++) begin
          if (t.A[i][k] > 0) npos++;
          if (t.A[i][k] < 0) nneg++;
          if (t.A[i][k] == -128 || t.A[i][k] == 127) saw_extreme = 1;
        end
      for (int k = 0; k < t.K; k++)
        for (int j = 0; j < C; j++) begin
          if (t.B[k][j] > 0) npos++;
          if (t.B[k][j] < 0) nneg++;
          if (t.B[k][j] == -128 || t.B[k][j] == 127) saw_extreme = 1;
        end

      if (npos > 0 && nneg > 0) mixed_sign++;
      else if (npos > 0) all_pos++;
      else if (nneg > 0) all_neg++;
      else saw_zero_txn = 1;
    endfunction

    // Returns 1 when every bin has at least one hit.
    function bit complete();
      return k_bins[0] > 0 && k_bins[1] > 0 && k_bins[2] > 0 &&
             k_bins[3] > 0 && k_bins[4] > 0 &&
             all_pos > 0 && all_neg > 0 && mixed_sign > 0 &&
             saw_extreme && saw_zero_txn;
    endfunction

    function void report();
      $display("COVERAGE: K bins = [%0d %0d %0d %0d %0d]",
               k_bins[0], k_bins[1], k_bins[2], k_bins[3], k_bins[4]);
      $display("COVERAGE: all_pos=%0d all_neg=%0d mixed=%0d extreme=%0d zero=%0d",
               all_pos, all_neg, mixed_sign, saw_extreme, saw_zero_txn);
      $display("COVERAGE: %s", complete() ? "100% of bins hit" : "INCOMPLETE");
    endfunction
  endclass

endpackage
