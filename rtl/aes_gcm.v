`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/11/2026 09:02:54 PM
// Design Name: 
// Module Name: aes_gcm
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


module aes_gcm(
    input              clk,
    input              rst_n,
    input              key_valid,      // pulse once when key/nonce are ready
    input      [127:0] key,
    input      [ 95:0] nonce,
    input              mode,           // 0 = encrypt, 1 = decrypt
    input      [127:0] aad_block,
    input              aad_valid,      // pulse once per new AAD block
    input              aad_last,
    input      [127:0] data_block,     // text(encrypt) or ciphertext(decrypt)
    input              data_valid,     // pulse once per new data block
    input      [ 63:0] aad_len_bits,
    input      [ 63:0] data_len_bits,
    input      [127:0] tag_in,         // received tag when mode = 1
    input              finish,         // pulse once after the last data block
    output reg [127:0] ct_block,       // cipher (encrypt) or text (decrypt)
    output reg         ct_valid,
    output reg [127:0] tag,
    output reg         tag_valid,      // meaningful when mode = 0
    output reg         auth_ok,        // meaningful when mode = 1
    output reg         done,
    output reg         next_block
);
 
  //--------------------------------------------------------------------
  // Pipelining strategy
  // --------------------
  // The PT/CT loop (S_PT_START / S_PT_WAIT) is the only place this
  // differs structurally from the original controller. As soon as the
  // AES core finishes the keystream for block i (S_PT_WAIT), the
  // resulting ciphertext is handed off to the GHASH arbiter below and
  // the controller immediately loops back to request block i+1 and
  // re-launch the AES core -- it no longer blocks on the ~8-cycle GHASH
  // op the way the original S_COMPUTE_CT state did. GHASH of block i
  // then runs concurrently with the ~11-cycle AES encryption of block
  // i+1, hiding GHASH's latency almost entirely.
  //
  // Because AES core latency (~11 cyc) > GHASH latency (~8 cyc), and the
  // controller can't even start AES(i+1) earlier than one cycle after
  // AES(i) finishes, GHASH(i) is guaranteed to finish before AES(i+1)
  // does. That means at most one GHASH request is ever outstanding at a
  // time, so a single-entry pending register (not a deep FIFO or a
  // second GHASH engine) is sufficient to keep the inherently-serial
  // GHASH accumulator chain correctly ordered. This is the invariant
  // that makes the single-engine reuse safe; it is a property of the
  // fixed core latencies, not something enforced by handshaking.
  //
  // Net effect: effective per-block latency drops from ~19 cycles
  // (11 AES + 8 GHASH, executed back-to-back) to ~11 cycles (bounded by
  // the AES core alone), with no extra AES or GHASH hardware.
  //
  // PATCH (0.02): the invariant above holds for block i vs block i+1
  // because AES(i+1) is always launched, giving GHASH(i) the "free"
  // cycles it needs to actually be dispatched and reflected in gh_busy.
  // The *last* PT block breaks that: there is no AES(i+1) after it, so
  // S_PT_DRAIN's original `ghash_idle` check (!gh_busy && !pend_valid)
  // could sample gh_busy/pend_valid on the very same cycle the last
  // block's hash_req is dispatched -- one cycle before the arbiter's
  // nonblocking update to gh_busy actually lands. That let S_PT_DRAIN
  // fall through to S_HASH_LEN and issue the length-block hash_req
  // while the last PT block's GHASH op was still in flight, corrupting
  // the accumulator order (wrong tag / hang). Fixed by folding
  // `hash_req` into the idle check so drain also waits for any
  // just-issued request to be absorbed by the arbiter first.
  //--------------------------------------------------------------------
  localparam S_IDLE        = 4'd0,
             S_COMPUTE_H   = 4'd1,
             S_COMPUTE_EJ0 = 4'd2,
             S_HASH_AAD    = 4'd3,
             S_COMPUTE_AAD = 4'd4,
             S_PT_START    = 4'd5,   // request next PT/CT block, launch AES(ctr)
             S_PT_WAIT     = 4'd6,   // AES done -> ct out, hand off to GHASH, loop
             S_PT_DRAIN    = 4'd7,   // last block: wait for the final GHASH op
             S_HASH_LEN    = 4'd8,
             S_COMPUTE_LEN = 4'd9,
             S_FINAL_TAG   = 4'd10,
             S_AUTH        = 4'd11,
             S_DONE        = 4'd12;
 
  reg [  3:0] state;
  reg [127:0] H;
  reg [127:0] tag_mask;
  reg [127:0] ghash_acc;
  reg [ 31:0] ctr;
  reg [127:0] pt_reg;      // latched plaintext/ciphertext for the in-flight block
 
  reg aes_start, gh_start;
  wire aes_done, gh_done;
 
  reg  [127:0] aes_in;
  wire [127:0] aes_out;
  wire         aes_busy;
  reg  [127:0] gh_x;
  wire [127:0] gh_z;
 
  //--------------------------------------------------------------------
  // GHASH arbiter: the single point of access to the one GHASH engine.
  //
  // hash_req/hash_req_blk request that a RAW block (NOT yet XORed with
  // the running accumulator) be folded into ghash_acc. The XOR against
  // the accumulator is deliberately deferred to dispatch time (using
  // ghash_acc, or the fresh gh_z on a same-cycle hand-off) rather than
  // being computed at request time, because the accumulator chain is
  // serial: the correct value to XOR against for block i only exists
  // once block i-1's GHASH op has actually completed, which may still
  // be in flight when block i's request is issued.
  //--------------------------------------------------------------------
  reg         hash_req;
  reg [127:0] hash_req_blk;
 
  reg         gh_busy;
  reg         pend_valid;
  reg [127:0] pend_blk;
 
  // PATCH (0.02): include hash_req so a request dispatched THIS cycle
  // (whose effect on gh_busy hasn't landed yet) still counts as "busy"
  // for anyone checking idle status this same cycle.
  wire ghash_idle  = !gh_busy && !pend_valid && !hash_req;
  // One-shot accumulator reset at the start of every message. Combinational
  // (not a registered pulse) so it lands on the exact same edge as the
  // S_COMPUTE_EJ0 -> S_HASH_AAD transition, with no risk of colliding with
  // (or being masked by) the first AAD hash_req.
  wire ghash_reset = (state == S_COMPUTE_EJ0) && aes_done;
 
  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state        <= S_IDLE;
      ghash_acc    <= 128'h0;
      ct_block     <= 128'd0;
      ct_valid     <= 1'b0;
      tag          <= 128'd0;
      tag_valid    <= 1'b0;
      auth_ok      <= 1'b0;
      done         <= 1'b0;
      next_block   <= 1'b0;
      aes_start    <= 1'b0;
      gh_start     <= 1'b0;
      ctr          <= 32'b0;
      pt_reg       <= 128'h0;
      hash_req     <= 1'b0;
      hash_req_blk <= 128'h0;
      gh_busy      <= 1'b0;
      pend_valid   <= 1'b0;
      pend_blk     <= 128'h0;
 
    end else begin
      done       <= 1'b0;
      aes_start  <= 1'b0;
      ct_valid   <= 1'b0;
      tag_valid  <= 1'b0;
      next_block <= 1'b0;
      hash_req   <= 1'b0;
      gh_start   <= 1'b0;
 
      case (state)
        S_IDLE:
        if (key_valid) begin
          aes_in    <= 128'h0;
          aes_start <= 1'b1;
          state     <= S_COMPUTE_H;
        end
 
        S_COMPUTE_H:
        if (aes_done) begin
          H         <= aes_out;
          aes_in    <= {nonce, 32'h00000001};
          aes_start <= 1'b1;
          state     <= S_COMPUTE_EJ0;
        end
 
        S_COMPUTE_EJ0:
        if (aes_done) begin
          tag_mask   <= aes_out;
          ctr        <= 32'h00000001;  // counter starts at J0+1 for PT
          state      <= S_HASH_AAD;    // ghash_reset (comb, above) clears
          next_block <= 1'b1;          // ghash_acc/gh_busy/pend on this edge
        end
 
        S_HASH_AAD: begin
          if (aad_valid) begin
            hash_req     <= 1'b1;
            hash_req_blk <= aad_block;
            state        <= S_COMPUTE_AAD;
          end else state <= S_PT_START;
        end
 
        S_COMPUTE_AAD:
        if (gh_done) begin
          if (aad_last) state <= S_PT_START;
          else state <= S_HASH_AAD;
          next_block <= 1'b1;
        end
 
        // ---------------- pipelined PT/CT loop ----------------------
        S_PT_START:
        if (data_valid) begin
          pt_reg    <= data_block;
          ctr       <= ctr + 32'h1;
          aes_in    <= {nonce, ctr + 32'h1};
          aes_start <= 1'b1;
          state     <= S_PT_WAIT;
        end
 
        S_PT_WAIT:
        if (aes_done) begin
          ct_block     <= aes_out ^ pt_reg;
          ct_valid     <= 1'b1;
          hash_req     <= 1'b1;
          hash_req_blk <= mode ? pt_reg : (aes_out ^ pt_reg);
          if (finish) begin
            state <= S_PT_DRAIN;        // no more blocks: just drain GHASH
          end else begin
            next_block <= 1'b1;         // pull block i+1 now --
            state      <= S_PT_START;   // its AES overlaps GHASH of block i
          end
        end
 
        S_PT_DRAIN:
        if (ghash_idle) state <= S_HASH_LEN;
        // ---------------------------------------------------------------
 
        S_HASH_LEN: begin
          hash_req     <= 1'b1;
          hash_req_blk <= {aad_len_bits, data_len_bits};
          state        <= S_COMPUTE_LEN;
        end
 
        S_COMPUTE_LEN:
        if (gh_done) state <= S_FINAL_TAG;
 
        S_FINAL_TAG: begin
          tag        <= ghash_acc ^ tag_mask;
          tag_valid  <= 1'b1;
          state      <= (mode ? S_AUTH : S_DONE);
          next_block <= 1'b1;
        end
 
        S_AUTH: begin
          if (tag_in == tag) auth_ok <= 1'b1;
          state <= S_DONE;
        end
 
        S_DONE: begin
          done  <= 1'b1;
          state <= (key_valid) ? S_IDLE : S_DONE;
        end
 
        default: state <= S_IDLE;
      endcase
 
      //------------------------------------------------------------------
      // GHASH arbiter -- runs every cycle, independent of `state` above.
      // Single writer of ghash_acc/gh_busy/pend_valid/pend_blk/gh_x/gh_start.
      //------------------------------------------------------------------
      if (ghash_reset) begin
        ghash_acc  <= 128'h0;
        gh_busy    <= 1'b0;
        pend_valid <= 1'b0;
      end else if (hash_req) begin
        if (gh_busy && !gh_done) begin
          // engine occupied and not finishing this cycle -> queue it
          pend_valid <= 1'b1;
          pend_blk   <= hash_req_blk;
        end else if (gh_done) begin
          // engine finishing this very cycle -> zero-bubble hand-off
          ghash_acc <= gh_z;
          gh_x      <= gh_z ^ hash_req_blk;
          gh_start  <= 1'b1;
          gh_busy   <= 1'b1;
        end else begin
          // engine idle -> dispatch now
          gh_x     <= ghash_acc ^ hash_req_blk;
          gh_start <= 1'b1;
          gh_busy  <= 1'b1;
        end
      end else if (gh_done) begin
        ghash_acc <= gh_z;
        if (pend_valid) begin
          gh_x       <= gh_z ^ pend_blk;
          gh_start   <= 1'b1;
          gh_busy    <= 1'b1;
          pend_valid <= 1'b0;
        end else begin
          gh_busy <= 1'b0;
        end
      end
 
    end
  end
 
  ghash_engine gash_block (
      .clk  (clk),
      .rst_n(rst_n),
      .start(gh_start),
      .x    (gh_x),      // multiplicand
      .h    (H),         // hash subkey H = AES_encrypt(key, 128'h0)
      .z    (gh_z),      // result: x . h  in GF(2^128)
      .done (gh_done)
  );
 
  aes_ecb ecb_block (
      .clk       (clk),
      .rst_n     (rst_n),
      .start     (aes_start),
      .plaintext (aes_in),
      .key       (key),
      .busy      (aes_busy),
      .done      (aes_done),
      .ciphertext(aes_out)
  );
 
endmodule
