`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/12/2026 12:54:54 AM
// Design Name: 
// Module Name: aes_gcm_ahb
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
// Module Name: aes_gcm_ahb
// Description: AMBA AHB-Lite slave wrapper for the aes_gcm core.
//
// Bus behavior:
//   - Zero-wait-state slave: HREADYOUT is tied high, HRESP is always OKAY.
//   - Standard two-phase AHB-Lite pipeline: address phase is captured on
//     HREADY, the actual register write/read happens in the following
//     data phase (haddr_ph/hwrite_ph/hsel_ph).
//   - All registers are 32-bit, word-aligned. HADDR[7:0] is decoded here;
//     the parent SoC's address decoder / HSEL generation selects this
//     block's base address range.
//
// Why AHB-Lite (not full AHB or AXI):
//   Single master, single outstanding transfer, no split/retry, no burst
//   requirement for this peripheral -- AHB-Lite gives the memory-mapped
//   register access this core needs without paying for AHB's arbiter/
//   multi-master logic or AXI's multi-channel handshake, matching the
//   "lightweight" positioning of the core itself.
//
// Pulse handling:
//   key_valid, aad_valid, data_valid, finish are single-cycle strobes on
//   aes_gcm's input side. They are generated directly from a CTRL-register
//   write (the write's data phase IS the one cycle the strobe is high),
//   so no separate pulse-stretcher is needed. mode and aad_last are level
//   registers, held until rewritten.
//
//   ct_valid, tag_valid, auth_ok, done, next_block are single-cycle
//   pulses/status FROM aes_gcm. A polling CPU could miss a one-cycle
//   pulse, so each is latched into a sticky STATUS bit, write-1-to-clear
//   (W1C) via the STATUS register. CT_BLOCK/TAG_OUT data is captured
//   into read registers on the same edge the sticky bit is set, so by
//   the time software sees STATUS.ct_valid=1, CT_BLOCK already holds the
//   corresponding data.
//
// Register map (byte offsets, 32-bit registers):
//   0x00 CTRL        W  : [0]=key_valid_pulse [1]=mode(level)
//                         [2]=aad_valid_pulse [3]=aad_last(level)
//                         [4]=data_valid_pulse [5]=finish_pulse
//   0x04 STATUS      R/W1C: [0]=ct_valid [1]=tag_valid [2]=auth_ok
//                         [3]=done [4]=next_block [5]=aes_busy(passthrough, RO)
//   0x10-0x1C KEY0-3      W  : key[127:0], word0=key[31:0] ... word3=key[127:96]
//   0x20-0x28 NONCE0-2    W  : nonce[95:0]
//   0x30-0x3C AAD_BLK0-3  W  : aad_block[127:0]
//   0x40-0x4C DATA_BLK0-3 W  : data_block[127:0]
//   0x50-0x54 AAD_LEN0-1  W  : aad_len_bits[63:0],  word0=[31:0] word1=[63:32]
//   0x58-0x5C DATA_LEN0-1 W  : data_len_bits[63:0], word0=[31:0] word1=[63:32]
//   0x60-0x6C TAGIN0-3    W  : tag_in[127:0] (mode=1/decrypt only)
//   0x70-0x7C CT_BLK0-3   R  : ct_block[127:0], latched on ct_valid
//   0x80-0x8C TAGOUT0-3   R  : tag[127:0], latched on tag_valid
//////////////////////////////////////////////////////////////////////////////////

module aes_gcm_ahb (
    // AHB-Lite slave port
    input         HCLK,
    input         HRESETn,
    input         HSEL,
    input  [31:0] HADDR,
    input         HWRITE,
    input  [1:0]  HTRANS,      // 2'b00 IDLE, 2'b10 NONSEQ, 2'b11 SEQ
    input  [2:0]  HSIZE,       // unused: all accesses treated as word
    input  [31:0] HWDATA,
    input         HREADY,
    output [31:0] HRDATA,
    output        HREADYOUT,
    output [1:0]  HRESP
);

  localparam ADDR_CTRL      = 8'h00;
  localparam ADDR_STATUS    = 8'h04;
  localparam ADDR_KEY0      = 8'h10;
  localparam ADDR_NONCE0    = 8'h20;
  localparam ADDR_AADBLK0   = 8'h30;
  localparam ADDR_DATABLK0  = 8'h40;
  localparam ADDR_AADLEN0   = 8'h50;
  localparam ADDR_DATALEN0  = 8'h58;
  localparam ADDR_TAGIN0    = 8'h60;
  localparam ADDR_CTBLK0    = 8'h70;
  localparam ADDR_TAGOUT0   = 8'h80;

  //--------------------------------------------------------------------
  // AHB-Lite address-phase capture -> data-phase execution
  //--------------------------------------------------------------------
  reg [7:0] haddr_ph;
  reg       hwrite_ph;
  reg       hsel_ph;

  wire      xfer_valid = HSEL && HTRANS[1]; // NONSEQ or SEQ, address phase

  always @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn) begin
      haddr_ph  <= 8'h0;
      hwrite_ph <= 1'b0;
      hsel_ph   <= 1'b0;
    end else if (HREADY) begin
      haddr_ph  <= HADDR[7:0];
      hwrite_ph <= HWRITE;
      hsel_ph   <= xfer_valid;
    end
  end

  wire do_write = hsel_ph &&  hwrite_ph;
  wire do_read  = hsel_ph && !hwrite_ph;

  assign HREADYOUT = 1'b1;      // zero-wait-state slave
  assign HRESP      = 2'b00;    // always OKAY

  //--------------------------------------------------------------------
  // Register storage
  //--------------------------------------------------------------------
  reg [127:0] r_key;
  reg [ 95:0] r_nonce;
  reg         r_mode;
  reg         r_aad_last;
  reg [127:0] r_aad_block;
  reg [127:0] r_data_block;
  reg [ 63:0] r_aad_len;
  reg [ 63:0] r_data_len;
  reg [127:0] r_tag_in;

  // Pulses driven straight from CTRL writes (single cycle: the write's
  // own data-phase cycle).
  wire ctrl_write   = do_write && (haddr_ph == ADDR_CTRL);
  wire key_valid_p  = ctrl_write && HWDATA[0];
  wire aad_valid_p  = ctrl_write && HWDATA[2];
  wire data_valid_p = ctrl_write && HWDATA[4];
  reg r_finish;

  always @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn) begin
      r_key        <= 128'h0;
      r_nonce      <= 96'h0;
      r_mode       <= 1'b0;
      r_finish     <= 1'b0;
      r_aad_last   <= 1'b0;
      r_aad_block  <= 128'h0;
      r_data_block <= 128'h0;
      r_aad_len    <= 64'h0;
      r_data_len   <= 64'h0;
      r_tag_in     <= 128'h0;
     
    end else begin
    if (key_valid_p)
            r_finish <= 1'b0;
    if (do_write) begin
      case (haddr_ph)
        ADDR_CTRL: begin
          r_mode     <= HWDATA[1];
          r_aad_last <= HWDATA[3];
          r_finish   <= HWDATA[5];
        end
        ADDR_KEY0+0:  r_key[ 31:  0] <= HWDATA;
        ADDR_KEY0+4:  r_key[ 63: 32] <= HWDATA;
        ADDR_KEY0+8:  r_key[ 95: 64] <= HWDATA;
        ADDR_KEY0+12: r_key[127: 96] <= HWDATA;

        ADDR_NONCE0+0: r_nonce[31: 0]  <= HWDATA;
        ADDR_NONCE0+4: r_nonce[63:32]  <= HWDATA;
        ADDR_NONCE0+8: r_nonce[95:64]  <= HWDATA;

        ADDR_AADBLK0+0:  r_aad_block[ 31:  0] <= HWDATA;
        ADDR_AADBLK0+4:  r_aad_block[ 63: 32] <= HWDATA;
        ADDR_AADBLK0+8:  r_aad_block[ 95: 64] <= HWDATA;
        ADDR_AADBLK0+12: r_aad_block[127: 96] <= HWDATA;

        ADDR_DATABLK0+0:  r_data_block[ 31:  0] <= HWDATA;
        ADDR_DATABLK0+4:  r_data_block[ 63: 32] <= HWDATA;
        ADDR_DATABLK0+8:  r_data_block[ 95: 64] <= HWDATA;
        ADDR_DATABLK0+12: r_data_block[127: 96] <= HWDATA;

        ADDR_AADLEN0+0: r_aad_len[31: 0] <= HWDATA;
        ADDR_AADLEN0+4: r_aad_len[63:32] <= HWDATA;

        ADDR_DATALEN0+0: r_data_len[31: 0] <= HWDATA;
        ADDR_DATALEN0+4: r_data_len[63:32] <= HWDATA;

        ADDR_TAGIN0+0:  r_tag_in[ 31:  0] <= HWDATA;
        ADDR_TAGIN0+4:  r_tag_in[ 63: 32] <= HWDATA;
        ADDR_TAGIN0+8:  r_tag_in[ 95: 64] <= HWDATA;
        ADDR_TAGIN0+12: r_tag_in[127: 96] <= HWDATA;

        default: ; // reads (CT_BLK/TAG_OUT/STATUS) and unmapped: no write effect
      endcase
    end
  end
  end

  //--------------------------------------------------------------------
  // aes_gcm core instantiation
  //--------------------------------------------------------------------
  wire [127:0] core_ct_block;
  wire         core_ct_valid;
  wire [127:0] core_tag;
  wire         core_tag_valid;
  wire         core_auth_ok;
  wire         core_done;
  wire         core_next_block;

  aes_gcm u_aes_gcm (
      .clk           (HCLK),
      .rst_n         (HRESETn),
      .key_valid     (key_valid_p),
      .key           (r_key),
      .nonce         (r_nonce),
      .mode          (r_mode),
      .aad_block     (r_aad_block),
      .aad_valid     (aad_valid_p),
      .aad_last      (r_aad_last),
      .data_block    (r_data_block),
      .data_valid    (data_valid_p),
      .aad_len_bits  (r_aad_len),
      .data_len_bits (r_data_len),
      .tag_in        (r_tag_in),
      .finish        (r_finish),
      .ct_block      (core_ct_block),
      .ct_valid      (core_ct_valid),
      .tag           (core_tag),
      .tag_valid     (core_tag_valid),
      .auth_ok       (core_auth_ok),
      .done          (core_done),
      .next_block    (core_next_block)
  );

  //--------------------------------------------------------------------
  // Sticky status capture (W1C via STATUS register write)
  //--------------------------------------------------------------------
  reg [127:0] r_ct_block;
  reg [127:0] r_tag_out;
  reg         st_ct_valid;
  reg         st_tag_valid;
  reg         st_auth_ok;
  reg         st_done;
  reg         st_next_block;

  wire status_write = do_write && (haddr_ph == ADDR_STATUS);

  always @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn) begin
      r_ct_block    <= 128'h0;
      r_tag_out     <= 128'h0;
      st_ct_valid   <= 1'b0;
      st_tag_valid  <= 1'b0;
      st_auth_ok    <= 1'b0;
      st_done       <= 1'b0;
      st_next_block <= 1'b0;
    end else begin
      // Capture data + set sticky bit the cycle the core pulses valid.
      if (core_ct_valid) begin
        r_ct_block  <= core_ct_block;
        st_ct_valid <= 1'b1;
      end else if (status_write && HWDATA[0]) begin
        st_ct_valid <= 1'b0; // W1C
      end

      if (core_tag_valid) begin
        r_tag_out    <= core_tag;
        st_tag_valid <= 1'b1;
      end else if (status_write && HWDATA[1]) begin
        st_tag_valid <= 1'b0; // W1C
      end

      if (core_auth_ok) st_auth_ok <= 1'b1;
      else if (status_write && HWDATA[2]) st_auth_ok <= 1'b0;

      if (core_done) st_done <= 1'b1;
      else if (status_write && HWDATA[3]) st_done <= 1'b0;

      if (core_next_block) st_next_block <= 1'b1;
      else if (data_valid_p || (status_write && HWDATA[4]))
        st_next_block <= 1'b0; // cleared once CPU supplies the next block, or explicit W1C
    end
  end

  //--------------------------------------------------------------------
  // Read mux (combinational on the captured data-phase address)
  //--------------------------------------------------------------------
  reg [31:0] rdata;
  always @(*) begin
    rdata = 32'h0;
    if (do_read) begin
      case (haddr_ph)
        ADDR_STATUS: rdata = {26'h0, /*aes_busy passthrough left tied 0*/ 1'b0,
                               st_next_block, st_done, st_auth_ok,
                               st_tag_valid, st_ct_valid};

        ADDR_CTBLK0+0:  rdata = r_ct_block[ 31:  0];
        ADDR_CTBLK0+4:  rdata = r_ct_block[ 63: 32];
        ADDR_CTBLK0+8:  rdata = r_ct_block[ 95: 64];
        ADDR_CTBLK0+12: rdata = r_ct_block[127: 96];

        ADDR_TAGOUT0+0:  rdata = r_tag_out[ 31:  0];
        ADDR_TAGOUT0+4:  rdata = r_tag_out[ 63: 32];
        ADDR_TAGOUT0+8:  rdata = r_tag_out[ 95: 64];
        ADDR_TAGOUT0+12: rdata = r_tag_out[127: 96];

        default: rdata = 32'h0;
      endcase
    end
  end

  assign HRDATA = rdata;

endmodule