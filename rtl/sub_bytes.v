`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: sub_bytes
// Description: SubBytes datapath using exactly 8 composite-field aes_sbox
//              instances. Operates on ONE 64-bit half of the AES state per
//              call. The caller (aes_ecb FSM) is responsible for feeding the
//              upper 64 bits in one clock and the lower 64 bits in the next,
//              and registering each result (hi_sub_reg / lo_sub_reg).
//
//              This is a pure combinational module -- no clock, no state,
//              no latches. Synthesizes to 8 parallel S-box instances only.
//////////////////////////////////////////////////////////////////////////////////

module sub_bytes (
    input  [63:0] in,
    output [63:0] sb_out
);

    aes_sbox n7 ( .x(in[63:56]), .y(sb_out[63:56]) );
    aes_sbox n6 ( .x(in[55:48]), .y(sb_out[55:48]) );
    aes_sbox n5 ( .x(in[47:40]), .y(sb_out[47:40]) );
    aes_sbox n4 ( .x(in[39:32]), .y(sb_out[39:32]) );
    aes_sbox n3 ( .x(in[31:24]), .y(sb_out[31:24]) );
    aes_sbox n2 ( .x(in[23:16]), .y(sb_out[23:16]) );
    aes_sbox n1 ( .x(in[15:8]),  .y(sb_out[15:8])  );
    aes_sbox n0 ( .x(in[7:0]),   .y(sb_out[7:0])   );

endmodule


// `timescale 1ns / 1ps
// //////////////////////////////////////////////////////////////////////////////////
// // Company: 
// // Engineer: 
// // 
// // Create Date: 07/11/2026 03:01:18 PM
// // Design Name: 
// // Module Name: sub_bytes
// // Project Name: 
// // Target Devices: 
// // Tool Versions: 
// // Description: 
// // 
// // Dependencies: 
// // 
// // Revision:
// // Revision 0.01 - File Created
// // Additional Comments:
// // 
// //////////////////////////////////////////////////////////////////////////////////

// module sub_bytes (
//    input  [127:0] in,
//    output [127:0] sb_out
// );

// aes_sbox n15 (
//    .x(in[127:120]),
//    .y(sb_out[127:120])
// );

// aes_sbox n14 (
//    .x(in[119:112]),
//    .y(sb_out[119:112])
// );

// aes_sbox n13 (
//    .x(in[111:104]),
//    .y(sb_out[111:104])
// );

// aes_sbox n12 (
//    .x(in[103:96]),
//    .y(sb_out[103:96])
// );

// aes_sbox n11 (
//    .x(in[95:88]),
//    .y(sb_out[95:88])
// );

// aes_sbox n10 (
//    .x(in[87:80]),
//    .y(sb_out[87:80])
// );

// aes_sbox n9 (
//    .x(in[79:72]),
//    .y(sb_out[79:72])
// );

// aes_sbox n8 (
//    .x(in[71:64]),
//    .y(sb_out[71:64])
// );

// aes_sbox n7 (
//    .x(in[63:56]),
//    .y(sb_out[63:56])
// );

// aes_sbox n6 (
//    .x(in[55:48]),
//    .y(sb_out[55:48])
// );

// aes_sbox n5 (
//    .x(in[47:40]),
//    .y(sb_out[47:40])
// );

// aes_sbox n4 (
//    .x(in[39:32]),
//    .y(sb_out[39:32])
// );

// aes_sbox n3 (
//    .x(in[31:24]),
//    .y(sb_out[31:24])
// );

// aes_sbox n2 (
//    .x(in[23:16]),
//    .y(sb_out[23:16])
// );

// aes_sbox n1 (
//    .x(in[15:8]),
//    .y(sb_out[15:8])
// );

// aes_sbox n0 (
//    .x(in[7:0]),
//    .y(sb_out[7:0])
// );

// endmodule

// // `timescale 1ns / 1ps
// // //////////////////////////////////////////////////////////////////////////////////
// // // Module Name: sub_bytes (8-sbox / time-multiplexed version)
// // //
// // // Uses 8 aes_sbox instances instead of 16. Each sbox is shared between
// // // 2 bytes: sbox[k] handles bit-slice [127-8k -: 8] (upper half) on
// // // cycle 0, then bit-slice [63-8k -: 8] (lower half) on cycle 1.
// // // Because of that sharing, SubBytes now takes 2 clock cycles instead
// // // of being purely combinational, so clk/rst_n/start/done were added.
// // //////////////////////////////////////////////////////////////////////////////////
// // module sub_bytes (
// //     input               clk,
// //     input               rst_n,
// //     input               start,      // pulse 1 cycle to begin substitution
// //     input      [127:0]  in,
// //     output reg [127:0]  sb_out,     // valid when done=1
// //     output reg          busy,
// //     output reg          done        // 1-cycle pulse when sb_out is ready
// // );

// //     reg  [127:0] in_reg;
// //     reg          half_sel;   // 0 = upper 64 bits, 1 = lower 64 bits
// //     reg          running;

// //     wire [7:0] sbox_in  [0:7];
// //     wire [7:0] sbox_out [0:7];

// //     // Mux: pick upper-half byte or lower-half byte for each of the 8 sboxes
// //     genvar k;
// //     generate
// //         for (k = 0; k < 8; k = k + 1) begin : SBOX_MUX
// //             assign sbox_in[k] = half_sel
// //                                  ? in_reg[63  - 8*k -: 8]   // lower half byte
// //                                  : in_reg[127 - 8*k -: 8];  // upper half byte
// //         end
// //     endgenerate

// //     // ---------------------------------------------------------------
// //     // THE ONLY 8 sbox instances in this module
// //     // ---------------------------------------------------------------
// //     generate
// //         for (k = 0; k < 8; k = k + 1) begin : SBOX_INST
// //             aes_sbox u_sbox (
// //                 .x(sbox_in[k]),
// //                 .y(sbox_out[k])
// //             );
// //         end
// //     endgenerate

// //     // ---------------------------------------------------------------
// //     // Control FSM: cycle 0 -> capture upper half results,
// //     //              cycle 1 -> capture lower half results, assert done
// //     // ---------------------------------------------------------------
// //     always @(posedge clk or negedge rst_n) begin
// //         if (!rst_n) begin
// //             in_reg   <= 128'd0;
// //             sb_out   <= 128'd0;
// //             half_sel <= 1'b0;
// //             running  <= 1'b0;
// //             busy     <= 1'b0;
// //             done     <= 1'b0;
// //         end
// //         else begin
// //             done <= 1'b0; // default: pulse only when the final half completes

// //             if (start && !running) begin
// //                 in_reg   <= in;
// //                 half_sel <= 1'b0;
// //                 running  <= 1'b1;
// //                 busy     <= 1'b1;
// //             end
// //             else if (running) begin
// //                 if (!half_sel) begin
// //                     // capture sbox(upper-half bytes) into sb_out[127:64]
// //                     sb_out[127:64] <= { sbox_out[0], sbox_out[1], sbox_out[2], sbox_out[3],
// //                                         sbox_out[4], sbox_out[5], sbox_out[6], sbox_out[7] };
// //                     half_sel <= 1'b1;   // move to lower half next cycle
// //                 end
// //                 else begin
// //                     // capture sbox(lower-half bytes) into sb_out[63:0]
// //                     sb_out[63:0] <= { sbox_out[0], sbox_out[1], sbox_out[2], sbox_out[3],
// //                                        sbox_out[4], sbox_out[5], sbox_out[6], sbox_out[7] };
// //                     running <= 1'b0;
// //                     busy    <= 1'b0;
// //                     done    <= 1'b1;
// //                 end
// //             end
// //         end
// //     end

// // endmodule