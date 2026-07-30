`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/11/2026 09:56:44 PM
// Design Name: 
// Module Name: tb_aes_gcm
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


//////////////////////////////////////////////////////////////////////////////
// Testbench: tb_aes_gcm
//
// Self-checking testbench for the aes_gcm module.
//
// IMPORTANT - protocol notes derived from reading the DUT's FSM:
//   * key/nonce/mode must stay stable for the whole transaction (they are
//     read combinationally by internal states, not latched on key_valid).
//   * aad_valid/aad_block are sampled combinationally while the DUT is in
//     state S_HASH_AAD (localparam 4'd3).
//   * aad_last is sampled ONE OR MORE cycles later, in S_COMPUTE_AAD, once
//     gh_done fires -- so it must be held stable (not recomputed from a
//     free-running index) for the whole S_COMPUTE_AAD wait, not just the
//     single S_HASH_AAD cycle.
//   * data_valid/data_block are sampled combinationally while the DUT is in
//     state S_PT_START (localparam 4'd5).
//   * finish is sampled later, in S_PT_WAIT, once aes_done fires -- same
//     "must stay stable across the wait" requirement as aad_last.
//   * For 0 AAD blocks, the DUT falls through S_HASH_AAD straight to
//     S_PT_START WITHOUT another next_block pulse, so this TB drives
//     data_valid/aad_valid purely from `dut.state` (a whitebox hierarchical
//     reference) rather than trying to track next_block pulses, which
//     sidesteps that corner case entirely.
//   * This TB does not exercise the 0-AAD/0-PT-block case (empty message):
//     the FSM as written has no path out of S_PT_START without at least one
//     data_valid pulse, so a fully empty message (McGrew Test Case 1) is not
//     reachable through this interface.
//
// This file assumes aes_ecb and ghash_engine (instantiated inside aes_gcm)
// are available elsewhere in the project/compile list.
//
// Test vectors: McGrew/NIST GCM Test Case 2 and Test Case 3 (verified
// independently against a reference AES-GCM implementation), plus a custom
// block-aligned AAD+multi-block vector (also independently verified) used
// for an encrypt test and two decrypt/auth tests (tag match / tag mismatch).
//////////////////////////////////////////////////////////////////////////////

module tb_aes_gcm;

  // FSM state encodings copied from the DUT (must track aes_gcm.v)
  localparam S_HASH_AAD = 4'd3;
  localparam S_PT_START = 4'd5;

  // ------------------------------------------------------------------
  // Clock / reset
  // ------------------------------------------------------------------
  logic clk = 0;
  logic rst_n;
  always #5 clk = ~clk;  // 100 MHz

  // ------------------------------------------------------------------
  // DUT I/O
  // ------------------------------------------------------------------
  logic         key_valid;
  logic [127:0] key;
  logic [ 95:0] nonce;
  logic         mode;
  logic [127:0] aad_block;
  logic         aad_valid;
  logic         aad_last;
  logic [127:0] data_block;
  logic         data_valid;
  logic [ 63:0] aad_len_bits;
  logic [ 63:0] data_len_bits;
  logic [127:0] tag_in;
  logic         finish;

  wire [127:0] ct_block;
  wire         ct_valid;
  wire [127:0] tag;
  wire         tag_valid;
  wire         auth_ok;
  wire         done;
  wire         next_block;   // unused by this TB's driving scheme, monitored only

  aes_gcm dut (
      .clk          (clk),
      .rst_n        (rst_n),
      .key_valid    (key_valid),
      .key          (key),
      .nonce        (nonce),
      .mode         (mode),
      .aad_block    (aad_block),
      .aad_valid    (aad_valid),
      .aad_last     (aad_last),
      .data_block   (data_block),
      .data_valid   (data_valid),
      .aad_len_bits (aad_len_bits),
      .data_len_bits(data_len_bits),
      .tag_in       (tag_in),
      .finish       (finish),
      .ct_block     (ct_block),
      .ct_valid     (ct_valid),
      .tag          (tag),
      .tag_valid    (tag_valid),
      .auth_ok      (auth_ok),
      .done         (done),
      .next_block   (next_block)
  );

  // ------------------------------------------------------------------
  // Input block feeders -- driven purely from dut.state so the 0-AAD
  // fallthrough case and multi-cycle wait states are handled correctly.
  // ------------------------------------------------------------------
  logic [127:0] aad_arr[];
  logic [127:0] pt_arr[];
  int           aad_count, pt_count;
  int           aad_idx,   pt_idx;
  logic         aad_last_reg, finish_reg;

  assign aad_valid  = (dut.state == S_HASH_AAD) && (aad_idx < aad_count);
  assign aad_block  = (aad_idx < aad_count) ? aad_arr[aad_idx] : '0;
  assign aad_last   = aad_last_reg;

  assign data_valid = (dut.state == S_PT_START) && (pt_idx < pt_count);
  assign data_block = (pt_idx < pt_count) ? pt_arr[pt_idx] : '0;
  assign finish      = finish_reg;

  assign aad_len_bits  = aad_count * 128;
  assign data_len_bits = pt_count  * 128;

  always @(posedge clk) begin
    if (!rst_n) begin
      aad_idx      <= 0;
      pt_idx       <= 0;
      aad_last_reg <= 1'b0;
      finish_reg   <= 1'b0;
    end else begin
      if (aad_valid) begin
        aad_last_reg <= (aad_idx == aad_count - 1); // uses pre-increment idx
        aad_idx      <= aad_idx + 1;
      end
      if (data_valid) begin
        finish_reg <= (pt_idx == pt_count - 1);     // uses pre-increment idx
        pt_idx     <= pt_idx + 1;
      end
    end
  end

  // ------------------------------------------------------------------
  // Scoreboard bookkeeping
  // ------------------------------------------------------------------
  int pass_count = 0;
  int fail_count = 0;

  task automatic pulse_key(input logic [127:0] k, input logic [95:0] n, input logic m);
    @(posedge clk);
    key       <= k;
    nonce     <= n;
    mode      <= m;
    key_valid <= 1'b1;
    @(posedge clk);
    key_valid <= 1'b0;
  endtask

  // check_auth = 0 -> encrypt-mode test: check tag_valid/tag, and ct_block stream
  // check_auth = 1 -> decrypt-mode test: check auth_ok, and ct_block (recovered PT) stream
  task automatic run_test(
      input string        tname,
      input logic [127:0] tkey,
      input logic [95:0]  tnonce,
      input logic         tmode,
      input logic [127:0] taad[],
      input logic [127:0] tpt[],
      input logic [127:0] texp_out[],
      input logic [127:0] texp_tag,
      input logic [127:0] ttag_in,
      input logic         texp_auth,
      input bit           check_auth
  );
    logic [127:0] got_out[$];
    logic [127:0] got_tag;
    bit           tag_seen;
    bit           local_pass;
    int           i;

    // ---- reset & load this test's vectors ----
    rst_n     = 1'b0;
    key_valid = 1'b0;
    tag_in    = ttag_in;
    aad_arr   = taad;
    pt_arr    = tpt;
    aad_count = taad.size();
    pt_count  = tpt.size();
    repeat (3) @(posedge clk);
    rst_n = 1'b1;
    @(posedge clk);

    pulse_key(tkey, tnonce, tmode);

    got_out.delete();
    tag_seen = 1'b0;

    fork
      begin : capture
        forever begin
          @(posedge clk);
          if (ct_valid) got_out.push_back(ct_block);
          if (tag_valid) begin
            got_tag  = tag;
            tag_seen = 1'b1;
          end
          if (done) disable capture;
        end
      end
      begin : watchdog
        repeat (3000) @(posedge clk);
        $display("[%0t] TIMEOUT waiting for `done` in test \"%s\"", $time, tname);
        $fatal(1);
      end
    join_any
    disable watchdog;

    // ---- checks ----
    local_pass = 1'b1;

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
      if (auth_ok !== texp_auth) begin
        local_pass = 1'b0;
        $display("FAIL[%s]: auth_ok=%b expected=%b", tname, auth_ok, texp_auth);
      end
    end else begin
      if (!tag_seen) begin
        local_pass = 1'b0;
        $display("FAIL[%s]: tag_valid was never asserted", tname);
      end else if (got_tag !== texp_tag) begin
        local_pass = 1'b0;
        $display("FAIL[%s]: tag mismatch: got=%h exp=%h", tname, got_tag, texp_tag);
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
  // Test vectors
  // (verified against a reference AES-GCM implementation; TC2/TC3 also
  // match the published McGrew/NIST GCM test vectors verbatim)
  // ------------------------------------------------------------------

  // ---- McGrew/NIST Test Case 2: single block, no AAD ----
  logic [127:0] tc2_pt[]  = '{128'h00000000000000000000000000000000};
  logic [127:0] tc2_ct[]  = '{128'h0388dace60b6a392f328c2b971b2fe78};
  logic [127:0] tc2_aad[] = '{};
  localparam logic [127:0] TC2_KEY   = 128'h00000000000000000000000000000000;
  localparam logic [95:0]  TC2_NONCE = 96'h000000000000000000000000;
  localparam logic [127:0] TC2_TAG   = 128'hab6e47d42cec13bdf53a67b21257bddf;

  // ---- McGrew/NIST Test Case 3: four blocks, no AAD ----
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
  logic [127:0] tc3_aad[] = '{};
  localparam logic [127:0] TC3_KEY   = 128'hfeffe9928665731c6d6a8f9467308308;
  localparam logic [95:0]  TC3_NONCE = 96'hcafebabefacedbaddecaf888;
  localparam logic [127:0] TC3_TAG   = 128'h4d5c2af327cd64a62cf35abd2ba6fab4;

  // ---- Custom vector: 2 AAD blocks + 3 PT blocks (block-aligned) ----
  logic [127:0] c4_aad[] = '{
      128'h0102030405060708090a0b0c0d0e0f10,
      128'h101112131415161718191a1b1c1d1e1f
  };
  logic [127:0] c4_pt[] = '{
      128'h00112233445566778899aabbccddeeff,
      128'hffeeddccbbaa99887766554433221100,
      128'h0123456789abcdef0123456789abcdef
  };
  logic [127:0] c4_ct[] = '{
      128'hd2dcca0612c14af580a8bac826f0e704,
      128'h04b85ec2eefd56020a75a558cc8eb494,
      128'h136587e8359ca87bae3169d3f5073166
  };
  localparam logic [127:0] C4_KEY     = 128'h11112222333344445555666677778888;
  localparam logic [95:0]  C4_NONCE   = 96'haaaabbbbccccddddeeeeffff;
  localparam logic [127:0] C4_TAG     = 128'hd8f0706b72de7d8925fbb5a96aa49792;
  localparam logic [127:0] C4_BAD_TAG = 128'hdeadbeefdeadbeefdeadbeefdeadbeef;

  // ------------------------------------------------------------------
  // Test sequence
  // ------------------------------------------------------------------
  initial begin
    $dumpfile("tb_aes_gcm.vcd");
    $dumpvars(0, tb_aes_gcm);

    rst_n     = 1'b0;
    key_valid = 1'b0;
    tag_in    = '0;
    repeat (5) @(posedge clk);

    // 1) Encrypt: single block, no AAD (TC2)
    run_test("TC2_encrypt_1block", TC2_KEY, TC2_NONCE, 1'b0,
              tc2_aad, tc2_pt, tc2_ct, TC2_TAG, 128'h0, 1'b0, 1'b0);

    // 2) Encrypt: four blocks, no AAD -- exercises the pipelined PT/CT loop (TC3)
    run_test("TC3_encrypt_4block", TC3_KEY, TC3_NONCE, 1'b0,
              tc3_aad, tc3_pt, tc3_ct, TC3_TAG, 128'h0, 1'b0, 1'b0);

    // 3) Encrypt: 2 AAD blocks + 3 PT blocks -- exercises AAD hashing path
    run_test("C4_encrypt_AAD", C4_KEY, C4_NONCE, 1'b0,
              c4_aad, c4_pt, c4_ct, C4_TAG, 128'h0, 1'b0, 1'b0);

    // 4) Decrypt: feed back the ciphertext + correct tag -> auth_ok should be 1,
    //    and recovered ct_block stream should equal the original plaintext
    run_test("C4_decrypt_auth_pass", C4_KEY, C4_NONCE, 1'b1,
              c4_aad, c4_ct, c4_pt, 128'h0, C4_TAG, 1'b1, 1'b1);

    // 5) Decrypt: same ciphertext but a corrupted tag -> auth_ok should be 0
    run_test("C4_decrypt_auth_fail", C4_KEY, C4_NONCE, 1'b1,
              c4_aad, c4_ct, c4_pt, 128'h0, C4_BAD_TAG, 1'b0, 1'b1);

    $display("--------------------------------------------------");
    $display("TESTS COMPLETE: %0d passed, %0d failed", pass_count, fail_count);
    $display("--------------------------------------------------");
    if (fail_count != 0) $fatal(1, "One or more tests failed");
    $finish;
  end

endmodule
