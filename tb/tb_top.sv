// tb_top.sv — the testbench module (UVM: uvm_test + uvm_env).
//
// In full UVM the phases, sequencers and TLM connections come from the
// library. Here the module plays the environment: it owns the clock,
// instantiates the DUT, and calls the class objects from uvmlite_pkg in
// the classic order — build, drive, monitor, check, cover, report.
//
// Plusargs:
//   +SEED=<n>      seed for the random sequence (default 1)
//   +NTXNS=<n>     number of random transactions (default 200)
//   +CORRUPT       flip one output bit: the scoreboard MUST report errors
module tb_top;
  import uvmlite_pkg::*;

  localparam int T = KMAX + R + C;

  reg clk = 0;
  reg rst_n = 0;
  reg en = 0;
  reg signed [7:0] a_in [0:R-1];
  reg signed [7:0] b_in [0:C-1];
  wire signed [31:0] acc_flat [0:R*C-1];

  systolic_array dut (
    .clk(clk), .rst_n(rst_n), .en(en),
    .a_in(a_in), .b_in(b_in), .acc_flat(acc_flat)
  );

  always #5 clk = ~clk;

  // --- components (UVM: the env's children) ---
  Driver     driver;
  Monitor    monitor;
  Scoreboard scoreboard;
  Coverage   coverage;

  // Drive one transaction through the DUT and score the result.
  task automatic run_txn(MatmulTxn t);
    int flat [0:R*C-1];
    driver.load(t);
    @(negedge clk);
    rst_n = 0; en = 0;
    repeat (2) @(negedge clk);
    rst_n = 1;
    for (int cyc = 0; cyc < T; cyc++) begin
      en = 1;
      for (int r = 0; r < R; r++) a_in[r] = driver.a_stream[cyc*R+r];
      for (int c = 0; c < C; c++) b_in[c] = driver.b_stream[cyc*C+c];
      @(negedge clk);
    end
    en = 0;
    repeat (2) @(negedge clk);
    for (int i = 0; i < R*C; i++) flat[i] = acc_flat[i];
    monitor.sample(flat);
    scoreboard.check(t, monitor);
    coverage.sample(t);
  endtask

  initial begin
    int seed, ntxns;
    MatmulTxn t;

    driver     = new();
    monitor    = new();
    scoreboard = new();
    coverage   = new();

    if (!$value$plusargs("SEED=%d", seed))  seed = 1;
    if (!$value$plusargs("NTXNS=%d", ntxns)) ntxns = 200;
    monitor.corrupt = $test$plusargs("CORRUPT");

    // --- directed transactions (the corners we always want) ---
    t = new("identity");
    for (int i = 0; i < R; i++) t.A[i][i] = 1;
    for (int k = 0; k < KMAX; k++)
      for (int j = 0; j < C; j++) t.B[k][j] = (k * C + j) % 100 + 1;
    t.K = KMAX;
    run_txn(t);

    t = new("all-zeros");
    t.K = KMAX;
    run_txn(t);

    t = new("int8-extremes");
    t.K = KMAX;
    foreach (t.A[i, k]) t.A[i][k] = -128;
    foreach (t.B[k, j]) t.B[k][j] = -128;
    run_txn(t);

    t = new("all-positive");
    t.K = 8;
    for (int i = 0; i < R; i++)
      for (int k = 0; k < 8; k++) t.A[i][k] = (i + k) % 5 + 1;
    for (int k = 0; k < 8; k++)
      for (int j = 0; j < C; j++) t.B[k][j] = (k * j) % 7 + 1;
    run_txn(t);

    t = new("all-negative");
    t.K = 8;
    for (int i = 0; i < R; i++)
      for (int k = 0; k < 8; k++) t.A[i][k] = -((i * k) % 6) - 1;
    for (int k = 0; k < 8; k++)
      for (int j = 0; j < C; j++) t.B[k][j] = -((k + j) % 4) - 1;
    run_txn(t);

    t = new("K1-single-product");
    t.K = 1;
    t.A[0][0] = 7; t.B[0][0] = -6;
    run_txn(t);

    // --- constrained-random sequence (UVM: virtual sequence) ---
    for (int n = 0; n < ntxns; n++) begin
      t = new($sformatf("random-%0d", n));
      t.randomize_txn(seed * 100003 + n * 7919 + 17, 1, KMAX);
      run_txn(t);
    end

    // --- reports (UVM: report_phase) ---
    scoreboard.report();
    coverage.report();

    if (monitor.corrupt) begin
      // Fault injection: the run MUST have found errors, else the
      // scoreboard itself is broken.
      if (scoreboard.n_errors == 0) begin
        $display("UVM_LITE_RESULT: FAIL (corruption injected but not caught)");
      end else begin
        $display("UVM_LITE_RESULT: PASS (corruption correctly caught: %0d errors)",
                 scoreboard.n_errors);
      end
    end else if (scoreboard.n_errors != 0) begin
      $display("UVM_LITE_RESULT: FAIL (%0d errors)", scoreboard.n_errors);
    end else if (!coverage.complete()) begin
      $display("UVM_LITE_RESULT: FAIL (coverage incomplete)");
    end else begin
      $display("UVM_LITE_RESULT: PASS (%0d txns, %0d elements, coverage 100%%)",
               ntxns + 6, scoreboard.n_checked);
    end
    $finish;
  end
endmodule
