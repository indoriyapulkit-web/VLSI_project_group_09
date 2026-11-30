`timescale 1ns/1ps
// Self-checking testbench for muldiv (Task 09). Uses the real mul16 and div16.
// Prints a table: index, test ID, details, operands, expected, got, stall cycles, result.
// Ends with one line: PASS or FAIL: <n> errors.
module tb_muldiv;
  reg clk = 0, rst = 1, valid_in = 0, advance = 0, kill = 0;
  reg [2:0] op = 0;
  reg [15:0] a = 0, b = 0;
  wire [15:0] result;
  wire md_stall;
  integer errors = 0, tc = 0, i, w, e0, stl;

  muldiv dut (.clk(clk), .rst(rst), .valid_in(valid_in), .op(op), .a(a), .b(b),
              .advance(advance), .kill(kill), .result(result), .md_stall(md_stall));

  always #5 clk = ~clk;

  // ---------------- table output ----------------
  task header;
    begin
      $display("+-----+-------+------------------------------------------+------+------+----------+------+--------+--------+");
      $display("|  #  | ID    | Test case details                        |  A   |  B   | Expected | Got  | Stall  | Result |");
      $display("|     |       |                                          |      |      |          |      | cycles |        |");
      $display("+-----+-------+------------------------------------------+------+------+----------+------+--------+--------+");
    end
  endtask

  // shownum=0: expected/got are not numbers for this test, print "-"
  task row(input [8*5:1] id, input [8*40:1] desc, input [15:0] x, y, e, g,
           input shownum, input integer cyc, input ok);
    begin
      tc = tc + 1;
      if (shownum) $write("| %3d | %s | %s | %h | %h |   %h   | %h |", tc, id, desc, x, y, e, g);
      else         $write("| %3d | %s | %s | %h | %h |    -     |  -   |", tc, id, desc, x, y);
      if (cyc >= 0) $write("  %3d   |", cyc); else $write("   -    |");
      if (ok) $display("  PASS  |"); else $display("  FAIL  |");
    end
  endtask

  // present an M instruction and wait (valid_in held, like the pipeline) until md_stall drops
  task issue(input [2:0] o, input [15:0] x, y);
    begin
      @(negedge clk);
      op = o; a = x; b = y; valid_in = 1; advance = 0; #1;
      for (w = 0; w < 80 && md_stall; w = w + 1) begin
        @(negedge clk); a = ~x; b = ~y; #1;       // forwarding sources move on while EX is stalled
      end
      stl = w;
      if (md_stall) errors = errors + 1;
    end
  endtask

  task retire;                                    // instruction leaves EX
    begin advance = 1; @(negedge clk); advance = 0; end
  endtask

  task check(input [8*5:1] id, input [8*40:1] name, input [2:0] o, input [15:0] x, y, input [15:0] expected);
    begin
      e0 = errors;
      issue(o, x, y);
      if (result !== expected) errors = errors + 1;
      row(id, name, x, y, expected, result, 1, stl, errors == e0);
      retire; valid_in = 0;
    end
  endtask

  initial begin
    $dumpfile("tb_muldiv.vcd");
    $dumpvars(0, tb_muldiv);
    header;
    repeat (3) @(negedge clk);
    rst = 0;

    // T09-4 : all 8 operations
    check("T09-4", "MUL    : 6 * 7 (low half)",             3'd0, 16'd6,    16'd7,    16'd42);
    check("T09-4", "MULH   : -32768 * 4 (high half)",       3'd1, 16'h8000, 16'd4,    16'hFFFE);
    check("T09-4", "MULHSU : -2 * 3 (high half)",           3'd2, 16'hFFFE, 16'd3,    16'hFFFF);
    check("T09-4", "MULHU  : 65535 * 65535 (high half)",    3'd3, 16'hFFFF, 16'hFFFF, 16'hFFFE);
    check("T09-4", "DIV    : -7 / 2 (quotient)",            3'd4, 16'hFFF9, 16'd2,    16'hFFFD);
    check("T09-4", "DIVU   : 20 / 6 (quotient)",            3'd5, 16'd20,   16'd6,    16'd3);
    check("T09-4", "REM    : -7 % 2 (remainder)",           3'd6, 16'hFFF9, 16'd2,    16'hFFFF);
    check("T09-4", "REMU   : 20 % 6 (remainder)",           3'd7, 16'd20,   16'd6,    16'd2);

    // T09-5 : advance=0 for 5 cycles in DONE
    e0 = errors;
    issue(3'd1, 16'h8000, 16'd4);
    repeat (5) begin
      @(negedge clk);
      if (result !== 16'hFFFE || md_stall) errors = errors + 1;
    end
    row("T09-5", "advance=0 x5 in DONE: stable, no stall", 16'h8000, 16'd4, 16'hFFFE, result, 1, stl, errors == e0);
    retire; valid_in = 0;

    // T09-6 : operands change during BUSY
    e0 = errors;
    @(negedge clk); op = 3'd0; a = 16'h1234; b = 16'h0005; valid_in = 1; #1;
    for (i = 0; i < 10; i = i + 1) begin @(negedge clk); a = $random; b = $random; end
    while (md_stall) begin @(negedge clk); a = $random; b = $random; #1; end
    if (result !== 16'h5B04) errors = errors + 1;
    row("T09-6", "MUL, a/b change during BUSY", 16'h1234, 16'h0005, 16'h5B04, result, 1, -1, errors == e0);
    retire; valid_in = 0;

    // T09-7 : two M instructions back to back (valid_in stays 1)
    e0 = errors;
    issue(3'd0, 16'd7, 16'd6);
    if (result !== 16'd42) errors = errors + 1;
    row("T09-7", "back-to-back: 1st = MUL 7 * 6", 16'd7, 16'd6, 16'd42, result, 1, stl, errors == e0);
    e0 = errors;
    advance = 1; #1;                                       // first one leaves EX in this cycle
    if (md_stall) errors = errors + 1;
    @(negedge clk); advance = 0; op = 3'd5; a = 16'd100; b = 16'd7; #1;   // second one enters EX
    for (w = 0; w < 80 && md_stall; w = w + 1) begin @(negedge clk); #1; end
    stl = w;
    if (result !== 16'd14) errors = errors + 1;
    row("T09-7", "back-to-back: 2nd = DIVU 100 / 7", 16'd100, 16'd7, 16'd14, result, 1, stl, errors == e0);
    retire; valid_in = 0;

    // T09-8 : kill in DONE and in BUSY, then new operations work
    e0 = errors;
    issue(3'd0, 16'd3, 16'd3);                             // reach DONE
    kill = 1; @(negedge clk); kill = 0; valid_in = 0;      // kill in DONE
    @(negedge clk);
    if (md_stall) errors = errors + 1;
    row("T09-8", "kill in DONE: back to IDLE, no stall", 16'd3, 16'd3, 0, 0, 0, -1, errors == e0);
    e0 = errors;
    @(negedge clk); op = 3'd4; a = 16'd50; b = 16'd5; valid_in = 1; repeat (3) @(negedge clk);
    kill = 1; @(negedge clk); kill = 0; valid_in = 0;      // kill in BUSY (divide)
    repeat (25) @(negedge clk);
    row("T09-8", "kill in BUSY (divide): back to IDLE", 16'd50, 16'd5, 0, 0, 0, -1, errors == e0);
    check("T09-8", "MULH   : 0x4000 * 0x4000 after kill",   3'd1, 16'h4000, 16'h4000, 16'h1000);
    check("T09-8", "DIV    : 50 / 5 after kill",            3'd4, 16'd50,   16'd5,    16'd10);

    $display("+-----+-------+------------------------------------------+------+------+----------+------+--------+--------+");
    if (errors == 0) $display("PASS");
    else $display("FAIL: %0d errors", errors);
    $finish;
  end
endmodule
