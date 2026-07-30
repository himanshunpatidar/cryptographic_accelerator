`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/12/2026 01:01:03 AM
// Design Name: 
// Module Name: tb_aes_gcm_ahb
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

//////////////////////////////////////////////////////////////////////////////////
// Module Name: tb_aes_gcm_ahb
//
// Bus-level (AHB-Lite master BFM) self-checking testbench for aes_gcm_ahb.
//
// ============================================================================
// IMPORTANT - AAD-over-bus hazard (read before extending this TB to AAD tests)
// ============================================================================
// Reading aes_gcm.v's FSM: S_PT_START is a true wait-state --
//
//   S_PT_START: if (data_valid) begin ... state <= S_PT_WAIT; end
//   // (no else -> holds S_PT_START until data_valid arrives)
//
// but S_HASH_AAD is NOT:
//
//   S_HASH_AAD: begin
//     if (aad_valid) begin ... state <= S_COMPUTE_AAD; end
//     else state <= S_PT_START;     // falls through unconditionally otherwise
//   end
//
// S_HASH_AAD (and its re-entry point after S_COMPUTE_AAD) only samples
// aad_valid for exactly ONE cycle before moving on. The AHB wrapper's
// register-write pipeline (address phase -> data phase -> commit, a
// minimum of ~2-3 HCLK cycles from a CTRL write to the resulting
// aad_valid_p pulse reaching the core) cannot land inside a single-cycle
// acceptance window that starts at an a-priori-unknown cycle. Any real
// bus master (this BFM, or actual firmware polling STATUS.next_block)
// WILL miss it, and the core will silently treat the message as having
// zero (or fewer) AAD blocks than intended -- wrong tag, no error flagged.
//
// This is a core-side protocol bug, not something fixable in the AHB
// wrapper. Recommended fix before AAD can be driven over any bus with
// nonzero latency (AHB, APB, or otherwise): make S_HASH_AAD hold state
// like S_PT_START does, using aad_len_bits (already an existing input)
// to distinguish "no AAD at all" (skip immediately, once, only on first
// entry) from "waiting for the next AAD block" (hold until aad_valid,
// exactly mirroring S_PT_START's structure) rather than falling through
// unconditionally every cycle.
//
// Until that fix lands, this TB deliberately limits itself to zero-AAD
// vectors (TC2/TC3, both independently verified and already present in
// the original signal-level TB) driven end-to-end over the AHB bus, which
// is unaffected by the hazard above since the PT/CT loop's handshake is a
// real wait-state.
// ============================================================================
//
// Assumes aes_gcm_ahb (and the aes_gcm/aes_ecb/ghash_engine it wraps) are
// available elsewhere in the compile list.
//////////////////////////////////////////////////////////////////////////////

module tb_aes_gcm_ahb;

  // ------------------------------------------------------------------
  // Clock / reset
  // ------------------------------------------------------------------
  logic clk = 0;
  logic rst_n;
  always #5 clk = ~clk;  // 100 MHz

  // ------------------------------------------------------------------
  // AHB-Lite master signals
  // ------------------------------------------------------------------
  logic         HSEL;
  logic [31:0]  HADDR;
  logic         HWRITE;
  logic [1:0]   HTRANS;
  logic [2:0]   HSIZE;
  logic [31:0]  HWDATA;
  logic         HREADY;
  wire  [31:0]  HRDATA;
  wire          HREADYOUT;
  wire  [1:0]   HRESP;

  localparam [1:0] TRANS_IDLE   = 2'b00;
  localparam [1:0] TRANS_NONSEQ = 2'b10;

  assign HREADY = HREADYOUT;  // single-slave system: HREADY is just this slave's HREADYOUT

  aes_gcm_ahb dut (
      .HCLK     (clk),
      .HRESETn  (rst_n),
      .HSEL     (HSEL),
      .HADDR    (HADDR),
      .HWRITE   (HWRITE),
      .HTRANS   (HTRANS),
      .HSIZE    (HSIZE),
      .HWDATA   (HWDATA),
      .HREADY   (HREADY),
      .HRDATA   (HRDATA),
      .HREADYOUT(HREADYOUT),
      .HRESP    (HRESP)
  );

  // ------------------------------------------------------------------
  // Register map (must track aes_gcm_ahb.v)
  // ------------------------------------------------------------------
  localparam ADDR_CTRL     = 32'h00;
  localparam ADDR_STATUS   = 32'h04;
  localparam ADDR_KEY0     = 32'h10;
  localparam ADDR_NONCE0   = 32'h20;
  localparam ADDR_AADBLK0  = 32'h30;
  localparam ADDR_DATABLK0 = 32'h40;
  localparam ADDR_AADLEN0  = 32'h50;
  localparam ADDR_DATALEN0 = 32'h58;
  localparam ADDR_TAGIN0   = 32'h60;
  localparam ADDR_CTBLK0   = 32'h70;
  localparam ADDR_TAGOUT0  = 32'h80;

  localparam CTRL_KEY_VALID  = 32'h01;
  localparam CTRL_MODE       = 32'h02;
  localparam CTRL_AAD_VALID  = 32'h04;
  localparam CTRL_AAD_LAST   = 32'h08;
  localparam CTRL_DATA_VALID = 32'h10;
  localparam CTRL_FINISH     = 32'h20;

  localparam ST_CT_VALID   = 0;
  localparam ST_TAG_VALID  = 1;
  localparam ST_AUTH_OK    = 2;
  localparam ST_DONE       = 3;
  localparam ST_NEXT_BLOCK = 4;

  // ------------------------------------------------------------------
  // AHB-Lite master BFM: single outstanding, non-pipelined transfers.
  // 3 HCLK edges per transfer:
  //   edge1: address phase asserted
  //   edge2: slave latches address phase into its pipeline registers;
  //          data phase (HWDATA, for writes) asserted from here
  //   edge3: slave commits the write / read data has been stable and
  //          is sampled (this slave is zero-wait-state throughout)
  // ------------------------------------------------------------------
  task automatic ahb_write(input [31:0] addr, input [31:0] data);
    @(posedge clk);
    HADDR  <= addr;
    HWRITE <= 1'b1;
    HTRANS <= TRANS_NONSEQ;
    HSEL   <= 1'b1;
    @(posedge clk);
    HWDATA <= data;
    HTRANS <= TRANS_IDLE;
    HSEL   <= 1'b0;
    @(posedge clk);
  endtask

  task automatic ahb_read(input [31:0] addr, output [31:0] data);
    @(posedge clk);
    HADDR  <= addr;
    HWRITE <= 1'b0;
    HTRANS <= TRANS_NONSEQ;
    HSEL   <= 1'b1;
    @(posedge clk);
    HTRANS <= TRANS_IDLE;
    HSEL   <= 1'b0;
    #1;                // let the combinational read mux settle post-edge
    data = HRDATA;
    @(posedge clk);
  endtask

  task automatic ahb_write128(input [31:0] base, input [127:0] val);
    ahb_write(base + 0,  val[ 31:  0]);
    ahb_write(base + 4,  val[ 63: 32]);
    ahb_write(base + 8,  val[ 95: 64]);
    ahb_write(base + 12, val[127: 96]);
  endtask

  task automatic ahb_write96(input [31:0] base, input [95:0] val);
    ahb_write(base + 0, val[31: 0]);
    ahb_write(base + 4, val[63:32]);
    ahb_write(base + 8, val[95:64]);
  endtask

  task automatic ahb_write64(input [31:0] base, input [63:0] val);
    ahb_write(base + 0, val[31: 0]);
    ahb_write(base + 4, val[63:32]);
  endtask

  task automatic ahb_read128(input [31:0] base, output [127:0] val);
    logic [31:0] w0, w1, w2, w3;
    ahb_read(base + 0,  w0);
    ahb_read(base + 4,  w1);
    ahb_read(base + 8,  w2);
    ahb_read(base + 12, w3);
    val = {w3, w2, w1, w0};
  endtask

  // Compose and issue one CTRL write. mode_bit/aad_last_bit are the
  // level bits a real driver must re-supply every CTRL write (they are
  // not preserved by the wrapper across writes) -- this task mirrors
  // that requirement rather than hiding it.
  task automatic ctrl_write(
      input logic mode_bit,
      input logic aad_last_bit,
      input logic key_valid_p,
      input logic aad_valid_p,
      input logic data_valid_p,
      input logic finish_p
  );
    logic [31:0] w;
    w = {26'h0, finish_p, data_valid_p, aad_last_bit, aad_valid_p, mode_bit, key_valid_p};
    ahb_write(ADDR_CTRL, w);
  endtask

  // Poll STATUS until the given bit is 1, with a bounded number of AHB
  // read attempts so a stuck core fails the test instead of hanging sim.
  task automatic poll_status_bit(input int bit_idx, input string what, input int max_polls = 2000);
    logic [31:0] st;
    int          n;
    n = 0;
    forever begin
      ahb_read(ADDR_STATUS, st);
      if (st[bit_idx]) return;
      n++;
      if (n > max_polls) begin
        $display("[%0t] TIMEOUT polling STATUS.%s", $time, what);
        $fatal(1);
      end
    end
  endtask

  task automatic status_w1c(input [31:0] bits);
    ahb_write(ADDR_STATUS, bits);
  endtask

  // ------------------------------------------------------------------
  // Scoreboard
  // ------------------------------------------------------------------
  int pass_count = 0;
  int fail_count = 0;

  // Full end-to-end test driven purely through AHB register accesses --
  // the same sequence a real firmware driver would issue. check_auth=0
  // is an encrypt-mode test (checks TAG_OUT); check_auth=1 is a
  // decrypt-mode test (checks STATUS.auth_ok).
  task automatic run_test_ahb(
      input string        tname,
      input logic [127:0] tkey,
      input logic [95:0]  tnonce,
      input logic         tmode,
      input logic [127:0] tpt[],       // data_block stream in (PT for encrypt, CT for decrypt)
      input logic [127:0] texp_out[],  // expected ct_block stream out
      input logic [127:0] texp_tag,
      input logic [127:0] ttag_in,
      input logic         texp_auth,
      input bit           check_auth
  );
    logic [127:0] got_out[$];
    logic [127:0] got_tag;
    logic [127:0] rd128;
    int           n = tpt.size();
    int           i;
    bit           local_pass = 1'b1;

    // ---- reset ----
    rst_n  = 1'b0;
    HSEL   = 1'b0;
    HTRANS = TRANS_IDLE;
    HWRITE = 1'b0;
    HADDR  = 32'h0;
    HWDATA = 32'h0;
    repeat (5) @(posedge clk);
    rst_n = 1'b1;
    repeat (2) @(posedge clk);

    // ---- load key/nonce/lengths, then key_valid+mode in one CTRL write ----
    ahb_write128(ADDR_KEY0,   tkey);
    ahb_write96 (ADDR_NONCE0, tnonce);
    ahb_write64 (ADDR_AADLEN0,  64'h0);           // no AAD in this bus-level suite (see header note)
    ahb_write64 (ADDR_DATALEN0, n * 128);
    if (check_auth) ahb_write128(ADDR_TAGIN0, ttag_in);

    ctrl_write(tmode, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0);  // key_valid pulse, mode set

    got_out.delete();

    // ---- ready for first block (fires once H/E(J0) are computed and the
    //      core has fallen through the (empty) AAD stage into S_PT_START) ----
    poll_status_bit(ST_NEXT_BLOCK, "next_block (initial)");

    for (i = 0; i < n; i++) begin
      if (i > 0) begin
        // previous block's ciphertext is ready and stable (sticky) --
        // read it out before it's overwritten by the block we're about
        // to dispatch.
        ahb_read128(ADDR_CTBLK0, rd128);
        got_out.push_back(rd128);
        status_w1c(32'h1 << ST_CT_VALID);
      end
      ahb_write128(ADDR_DATABLK0, tpt[i]);
      ctrl_write(tmode, 1'b0, 1'b0, 1'b0, 1'b1, (i == n - 1));  // data_valid (+finish on last)
      if (i < n - 1) poll_status_bit(ST_NEXT_BLOCK, "next_block (loop)");
    end

    // ---- drain: wait for the whole transaction to finish ----
    poll_status_bit(ST_DONE, "done");

    // last block's ciphertext, tag, and auth result are all stable by now
    ahb_read128(ADDR_CTBLK0, rd128);
    got_out.push_back(rd128);

    // ---- checks ----
    if (got_out.size() != texp_out.size()) begin
      local_pass = 1'b0;
      $display("FAIL[%s]: got %0d output blocks, expected %0d",
                tname, got_out.size(), texp_out.size());
    end else begin
      for (i = 0; i < texp_out.size(); i++) begin
        if (got_out[i] !== texp_out[i]) begin
          local_pass = 1'b0;
          $display("FAIL[%s]: output block %0d mismatch: got=%h exp=%h",
                    tname, i, got_out[i], texp_out[i]);
        end
      end
    end

    if (check_auth) begin
      logic [31:0] st;
      ahb_read(ADDR_STATUS, st);
      if (st[ST_AUTH_OK] !== texp_auth) begin
        local_pass = 1'b0;
        $display("FAIL[%s]: auth_ok=%b expected=%b", tname, st[ST_AUTH_OK], texp_auth);
      end
    end else begin
      logic [31:0] st;
      ahb_read(ADDR_STATUS, st);
      if (!st[ST_TAG_VALID]) begin
        local_pass = 1'b0;
        $display("FAIL[%s]: STATUS.tag_valid was never set", tname);
      end else begin
        ahb_read128(ADDR_TAGOUT0, got_tag);
        if (got_tag !== texp_tag) begin
          local_pass = 1'b0;
          $display("FAIL[%s]: tag mismatch: got=%h exp=%h", tname, got_tag, texp_tag);
        end
      end
    end

    if (local_pass) begin
      pass_count++;
      $display("PASS[%s]", tname);
    end else begin
      fail_count++;
    end
  endtask

  // ------------------------------------------------------------------
  // Test vectors -- McGrew/NIST GCM Test Case 2 and 3 (zero AAD; carried
  // over from the signal-level TB, where the header notes they were also
  // independently verified against a reference AES-GCM implementation).
  // C4 (2 AAD blocks) is intentionally NOT run here -- see header note.
  // ------------------------------------------------------------------
  logic [127:0] tc2_pt[]  = '{128'h00000000000000000000000000000000};
  logic [127:0] tc2_ct[]  = '{128'h0388dace60b6a392f328c2b971b2fe78};
  localparam logic [127:0] TC2_KEY   = 128'h00000000000000000000000000000000;
  localparam logic [95:0]  TC2_NONCE = 96'h000000000000000000000000;
  localparam logic [127:0] TC2_TAG   = 128'hab6e47d42cec13bdf53a67b21257bddf;

  logic [127:0] tc3_pt[] = '{
      128'hd9313225f88406e5a55909c5aff5269a,
      128'h86a7a9531534f7da2e4c303d8a318a72,
      128'h1c3c0c95956809532fcf0e2449a6b525,
      128'hb16aedf5aa0de657ba637b391aafd255
  };
  logic [127:0] tc3_ct[] = '{
      128'h42831ec2217774244b7221b784d0d49c,
      128'he3aa212f2c02a4e035c17e2329aca12e,
      128'h21d514b25466931c7d8f6a5aac84aa05,
      128'h1ba30b396a0aac973d58e091473f5985
  };
  localparam logic [127:0] TC3_KEY   = 128'hfeffe9928665731c6d6a8f9467308308;
  localparam logic [95:0]  TC3_NONCE = 96'hcafebabefacedbaddecaf888;
  localparam logic [127:0] TC3_TAG   = 128'h4d5c2af327cd64a62cf35abd2ba6fab4;

  // ------------------------------------------------------------------
  // Test sequence
  // ------------------------------------------------------------------
  initial begin
    $dumpfile("tb_aes_gcm_ahb.vcd");
    $dumpvars(0, tb_aes_gcm_ahb);

    // 1) Encrypt, single block, no AAD, fully over AHB
    run_test_ahb("AHB_TC2_encrypt_1block", TC2_KEY, TC2_NONCE, 1'b0,
                 tc2_pt, tc2_ct, TC2_TAG, 128'h0, 1'b0, 1'b0);

    // 2) Encrypt, four blocks, no AAD -- exercises the pipelined PT/CT
    //    loop and the next_block poll/dispatch handshake over the bus
    run_test_ahb("AHB_TC3_encrypt_4block", TC3_KEY, TC3_NONCE, 1'b0,
                 tc3_pt, tc3_ct, TC3_TAG, 128'h0, 1'b0, 1'b0);

    // 3) Decrypt: feed the TC3 ciphertext + correct tag back in ->
    //    auth_ok should be 1, recovered ct_block stream == original PT
    run_test_ahb("AHB_TC3_decrypt_auth_pass", TC3_KEY, TC3_NONCE, 1'b1,
                 tc3_ct, tc3_pt, 128'h0, TC3_TAG, 1'b1, 1'b1);

    // 4) Decrypt: same ciphertext, corrupted tag -> auth_ok should be 0
    run_test_ahb("AHB_TC3_decrypt_auth_fail", TC3_KEY, TC3_NONCE, 1'b1,
                 tc3_ct, tc3_pt, 128'h0, 128'hdeadbeefdeadbeefdeadbeefdeadbeef,
                 1'b0, 1'b1);

    $display("--------------------------------------------------");
    $display("TESTS COMPLETE: %0d passed, %0d failed", pass_count, fail_count);
    $display("--------------------------------------------------");
    if (fail_count != 0) $fatal(1, "One or more tests failed");
    $finish;
  end

endmodule