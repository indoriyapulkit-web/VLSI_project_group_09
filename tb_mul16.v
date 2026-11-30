`timescale 1ns/1ps
// Self-checking testbench for mul16 (Task 09).
// Prints a table: index, test ID, details, operands, expected, got, cycles, result.
// Ends with one line: PASS or FAIL: <n> errors.
module tb_mul16;
  parameter IMPL = "ITER";           // override with -Ptb_mul16.IMPL=\"DSP\"
  reg clk = 0, rst = 1, start = 0, abort = 0, a_signed = 0, b_signed = 0;
  reg [15:0] a = 0, b = 0;
  wire busy, done;
  wire [31:0] product;
  integer errors = 0, tc = 0, k, i, n, e0, lat;
  reg seen;

  mul16 #(.IMPL(IMPL)) dut (.clk(clk), .rst(rst), .start(start), .abort(abort),
        .a(a), .b(b), .a_signed(a_signed), .b_signed(b_signed),
        .busy(busy), .done(done), .product(product));

  always #5 clk = ~clk;

  // ---------------- table output ----------------
  task header;
    begin
      $display("+-----+-------+------------------------------------------+------+------+----------+----------+-----+--------+");
      $display("|  #  | ID    | Test case details                        |  A   |  B   | Expected | Got      | Cyc | Result |");
      $display("+-----+-------+------------------------------------------+------+------+----------+----------+-----+--------+");
    end
  endtask

  // shownum=0: expected/got are not numbers for this test, print "-"
  task row(input [8*5:1] id, input [8*40:1] desc, input [15:0] x, y,
           input [31:0] e, g, input shownum, input integer cyc, input ok);
    begin
      tc = tc + 1;
      if (shownum) $write("| %3d | %s | %s | %h | %h | %h | %h |", tc, id, desc, x, y, e, g);
      else         $write("| %3d | %s | %s | %h | %h |    -     |    -     |", tc, id, desc, x, y);
      if (cyc >= 0) $write(" %3d |", cyc); else $write("  -  |");
      if (ok) $display("  PASS  |"); else $display("  FAIL  |");
    end
  endtask

  // reference product (sign/zero extend operands, multiply, keep 32 bits)
  function [31:0] ref(input [15:0] x, y, input xs, ys);
    reg signed [33:0] p;
    begin
      p = $signed({xs & x[15], xs & x[15], x}) * $signed({ys & y[15], ys & y[15], y});
      ref = p[31:0];
    end
  endfunction

  // one multiplication: start for one cycle, check latency (17) and product
  task run(input [8*5:1] id, input [15:0] x, y, input xs, ys, input [31:0] expected);
    reg [8*40:1] d;
    begin
      e0 = errors; lat = 0;
      @(negedge clk);
      a = x; b = y; a_signed = xs; b_signed = ys; start = 1;
      @(negedge clk);
      start = 0; a = ~x; b = ~y;              // operands change after start: must not matter
      seen = 0;
      for (k = 1; k <= 25 && !seen; k = k + 1) begin
        if (done) begin
          seen = 1; lat = k;
          if (k !== 17) errors = errors + 1;
          if (product !== expected) errors = errors + 1;
        end else @(negedge clk);
      end
      if (!seen) errors = errors + 1;
      if (xs && ys)       d = "signed x signed (MULH)";
      else if (xs && !ys) d = "signed x unsigned (MULHSU)";
      else                d = "unsigned x unsigned (MUL/MULHU)";
      row(id, d, x, y, expected, product, 1, lat, errors == e0);
    end
  endtask

  integer m;
  initial begin
    $dumpfile("tb_mul16.vcd");
    $dumpvars(0, tb_mul16);
    header;
    repeat (3) @(negedge clk);
    rst = 0;

    // T09-1 : simple products, all signedness modes
    run("T09-1", 16'd3,    16'd4,    0, 0, 32'h0000000C);
    run("T09-1", 16'd100,  16'd200,  0, 0, 32'h00004E20);
    run("T09-1", 16'd0,    16'd1234, 0, 0, 32'h00000000);
    run("T09-1", 16'd1,    16'd1234, 0, 0, 32'h000004D2);
    run("T09-1", 16'hFFFD, 16'd4,    1, 1, 32'hFFFFFFF4);
    run("T09-1", 16'h8000, 16'd4,    1, 1, 32'hFFFE0000);
    run("T09-1", 16'hFFFE, 16'hFFFD, 1, 1, 32'h00000006);
    run("T09-1", 16'hFFFE, 16'd3,    1, 0, 32'hFFFFFFFA);
    run("T09-1", 16'hFFFF, 16'hFFFF, 0, 0, 32'hFFFE0001);
    run("T09-1", 16'hFFFF, 16'd2,    0, 0, 32'h0001FFFE);
    // T09-1 : extra vectors against the reference model (modes MULHU, MULHSU, MULH in turn)
    for (i = 0; i < 12; i = i + 1) begin
      n = $random; m = i % 3;
      run("T09-1", n[15:0], n[31:16], (m != 0), (m == 2),
          ref(n[15:0], n[31:16], (m != 0), (m == 2)));
    end

    // T09-2 : latency 17, busy/done timing, product held
    e0 = errors; lat = 0;
    @(negedge clk); a = 16'h8000; b = 16'h0004; a_signed = 1; b_signed = 1; start = 1;
    if (busy || done) errors = errors + 1;
    @(negedge clk); start = 0;
    for (k = 1; k <= 17; k = k + 1) begin
      if (!busy) errors = errors + 1;
      if (done !== (k == 17)) errors = errors + 1;
      if (done && lat == 0) lat = k;
      if (k < 17) @(negedge clk);
    end
    if (product !== 32'hFFFE0000) errors = errors + 1;
    @(negedge clk);
    if (busy || done) errors = errors + 1;
    repeat (5) begin
      @(negedge clk);
      if (product !== 32'hFFFE0000 || busy || done) errors = errors + 1;
    end
    row("T09-2", "latency, busy/done timing, product held", 16'h8000, 16'h0004, 32'hFFFE0000, product, 1, lat, errors == e0);

    // T09-3 : abort in first / middle / last busy cycle
    for (n = 0; n < 3; n = n + 1) begin
      e0 = errors;
      @(negedge clk); a = 16'h1234; b = 16'h4321; a_signed = 0; b_signed = 0; start = 1;
      @(negedge clk); start = 0;                         // busy cycle 1 starts here
      repeat (n == 0 ? 0 : (n == 1 ? 7 : 15)) @(negedge clk);
      abort = 1;
      @(negedge clk); abort = 0;
      if (busy || done) errors = errors + 1;
      repeat (20) begin
        @(negedge clk);
        if (busy || done) errors = errors + 1;
      end
      if (n == 0) row("T09-3", "abort in first busy cycle: no done",  16'h1234, 16'h4321, 0, 0, 0, -1, errors == e0);
      if (n == 1) row("T09-3", "abort in middle busy cycle: no done", 16'h1234, 16'h4321, 0, 0, 0, -1, errors == e0);
      if (n == 2) row("T09-3", "abort in last busy cycle: no done",   16'h1234, 16'h4321, 0, 0, 0, -1, errors == e0);
    end
    run("T09-3", 16'd6, 16'd7, 0, 0, 32'd42);            // works again after abort

    $display("+-----+-------+------------------------------------------+------+------+----------+----------+-----+--------+");
    if (errors == 0) $display("PASS");
    else $display("FAIL: %0d errors", errors);
    $finish;
  end
endmodule
