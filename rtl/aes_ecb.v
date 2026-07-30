 `timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: aes_ecb
// Description: AES-128 iterative core, 8 S-box instances (in sub_bytes),
//              two-phase (upper/lower 64-bit) SubBytes, on-the-fly key
//              expansion overlapped with the round datapath.
//
//              Fully synthesizable: single clocked always block for the FSM,
//              all combinational logic is purely combinational (no latches),
//              no behavioral delays, no loops.
//
//              Latency: 32 clock cycles from 'start' sample to 'done' pulse.
//////////////////////////////////////////////////////////////////////////////////

module aes_ecb(
    input              clk,
    input              rst_n,
    // Control
    input              start,
    // Data
    input      [127:0] plaintext,
    input      [127:0] key,
    // Status
    output reg         busy,
    output reg         done,
    // Result
    output reg [127:0] ciphertext
);

    // ---------------------------------------------------
    // FSM state encoding (3 bits, 8 states -- fully used)
    // ---------------------------------------------------
    localparam IDLE    = 3'd0;
    localparam RHI     = 3'd1;  // main round: SubBytes upper 64 bits
    localparam RLO     = 3'd2;  // main round: SubBytes lower 64 bits
    localparam RFIN    = 3'd3;  // main round: SR+MC+ARK, register state_reg
    localparam FHI     = 3'd4;  // final round: SubBytes upper 64 bits
    localparam FLO     = 3'd5;  // final round: SubBytes lower 64 bits
    localparam FFIN    = 'd6;  // final round: SR+ARK (no MC), register ciphertext
    localparam DONE_ST = 3'd7;  // assert done for one cycle

    reg  [3:0]   state;
    reg  [127:0] state_reg;
    reg  [63:0]  hi_sub_reg;
    reg  [63:0]  lo_sub_reg;

    wire [3:0]   round;
    wire [127:0] round_key;   // debug/waveform only, unused by datapath
    wire [127:0] next_key;

    wire [63:0]  sb_in;
    wire [63:0]  sb_out;
    wire [127:0] full_sub;    // {hi_sub_reg, lo_sub_reg}
    wire [127:0] sr_out;
    wire [127:0] mc_out;
    wire [127:0] ark_round_out;  // SR->MC->ARK  (used by RFIN)
    wire [127:0] ark_final_out;  // SR->ARK      (used by FFIN, no MixColumns)

    // ---------------------------------------------------
    // SubBytes input mux: upper half during RHI/FHI,
    // lower half during RLO/FLO (and don't-care otherwise).
    // Purely combinational, no loop: depends only on
    // registered state_reg and registered state.
    // ---------------------------------------------------
    assign sb_in = (state == RHI || state == FHI) ? state_reg[127:64]
                                                    : state_reg[63:0];

    sub_bytes sb (
        .in     (sb_in),
        .sb_out (sb_out)
    );

    // Reassemble the two registered half-results for the round tail logic.
    assign full_sub = {hi_sub_reg, lo_sub_reg};

    shift_row sr (
        .in        (full_sub),
        .shift_out (sr_out)
    );

    mix_col mc (
        .in  (sr_out),
        .out (mc_out)
    );

    // Two ARK instances: one after MixColumns (main rounds), one directly
    // after ShiftRows (final round, no MixColumns). Both are trivial XOR
    // trees -- duplicating this costs a handful of gates, no S-boxes, no
    // extra registers.
    prestate_matrix ark_round (
        .in      (mc_out),
        .key     (round_key),
        .psm_out (ark_round_out)
    );

    prestate_matrix ark_final (
        .in      (sr_out),
        .key     (round_key),
        .psm_out (ark_final_out)
    );

    // ---------------------------------------------------
    // On-the-fly key expansion. Interface/semantics UNCHANGED
    // from the original module:
    //   - load_key loads key_reg = RoundKey0 = key
    //   - next_key is always the combinational RoundKey[round+1]
    //     derived from key_reg
    //   - next_round pulses exactly once per AES round, advancing
    //     key_reg/round together with the datapath's RFIN cycle.
    // Because next_key is combinational, it is ready with zero
    // extra wait cycles -- the key schedule is inherently overlapped
    // with the two SubBytes phases of every round.
    // ---------------------------------------------------
    key_expansion key_scheduler(
        .clk        (clk),
        .rst_n      (rst_n),
        .load_key   (state == start),
        .next_round (state == RHI || state == FHI),   // one pulse per main round only
        .key_in     (key),
        .round_key  (round_key),
        .next_key   (next_key),
        .round      (round)
    );

    // ---------------------------------------------------
    // Main FSM (single clocked always block -- flip-flops only,
    // no latches: every reg is driven on every reachable path).
    // ---------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= IDLE;
            busy       <= 1'b0;
            done       <= 1'b0;
            state_reg  <= 128'd0;
            hi_sub_reg <= 64'd0;
            lo_sub_reg <= 64'd0;
            ciphertext <= 128'd0;
        end
        else begin
            case (state)
                // -------------------------------------------
                IDLE: begin
                    done <= 1'b0;
                    if (start) begin
                        busy      <= 1'b1;
                        state_reg <= plaintext ^ key;   // AddRoundKey0
                        state     <= RHI;
                    end
                end
                // -------------------------------------------
                RHI: begin
                    hi_sub_reg <= sb_out;   // SubBytes(state_reg[127:64])
                    state      <= RLO;
                end
                // -------------------------------------------
                RLO: begin
                    lo_sub_reg <= sb_out;   // SubBytes(state_reg[63:0])
                    state      <= RFIN;
                end
                // -------------------------------------------
                RFIN: begin
                    // ShiftRows -> MixColumns -> AddRoundKey(next_key),
                    // all combinational, registered here in one cycle.
                    state_reg <= ark_round_out;
                    if (round == 4'd9)
                        state <= FHI;    // 9 main rounds done, do final round
                    else
                        state <= RHI;    // start next round immediately
                end
                // -------------------------------------------
                FHI: begin
                    hi_sub_reg <= sb_out;
                    state      <= FLO;
                end
                // -------------------------------------------
                FLO: begin
                    lo_sub_reg <= sb_out;
                    state      <= FFIN;
                end
                // -------------------------------------------
                FFIN: begin
                    // ShiftRows -> AddRoundKey(next_key = RoundKey10), no MC.
                    ciphertext <= ark_final_out;
                    state      <= DONE_ST;
                end
                // -------------------------------------------
                DONE_ST: begin
                    done  <= 1'b1;
                    busy  <= 1'b0;
                    state <= IDLE;
                end
                // -------------------------------------------
                default: state <= IDLE;
            endcase
        end
    end

endmodule
// `timescale 1ns / 1ps
// //////////////////////////////////////////////////////////////////////////////////
// // Company: 
// // Engineer: 
// // 
// // Create Date: 07/11/2026 03:01:18 PM
// // Design Name: 
// // Module Name: aes_ecb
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
// module aes_ecb(
//    input              clk,
//    input              rst_n,
//    // Control
//    input              start,
//    // Data
//    input      [127:0] plaintext,
//    input      [127:0] key,
//    // Status
//    output reg         busy,
//    output reg         done,
//    // Result
//    output reg [127:0] ciphertext
// );
// localparam IDLE  = 3'd0;
// localparam ROUND = 3'd1;
// localparam FINAL = 3'd2;

//    reg  [2:0]   state;
//    reg  [127:0] state_reg;

//    wire [3:0]   round;
//    wire [127:0] round_key;   
//    wire [127:0] next_key;    
//    wire [127:0] sb_out;
//    wire [127:0] sr_out;
//    wire [127:0] mc_out;
//    wire [127:0] round_out;

//    always @(posedge clk or negedge rst_n) begin
//        if(!rst_n) begin
//            state      <= IDLE;
//            busy       <= 1'b0;
//            done       <= 1'b0;
//            state_reg  <= 128'd0;
//            ciphertext <= 128'd0;
//        end
//        else begin
//        done  <= 1'b0;
//            case(state)
//                //---------------------------------------------------
//                IDLE: begin
//                    if(start) begin
//                        busy  <= 1'b1;
//                        state_reg <= plaintext ^ key;
//                        state <= ROUND;

//                    end
//                end
//                //---------------------------------------------------
//                ROUND: begin
//                    state_reg <= round_out;         // SubBytes->ShiftRows->MixColumns->ARK(next_key)
//                    if(round == 4'd8)                
//                        state <= FINAL;
//                    else
//                        state <= ROUND;
//                end
//                //---------------------------------------------------
//                FINAL: begin
//                    ciphertext <= sr_out ^ next_key; // SubBytes->ShiftRows->ARK(next_key=RK10), no MixColumns
//                    done       <= 1'b1;
//                    busy       <= 1'b0;
//                    state      <= IDLE;
//                end

//                default: state <= IDLE;
//            endcase
//        end
//    end

//    // ---------------------------------------------------
//    // Submodules
//    // ---------------------------------------------------
//    key_expansion key_scheduler(
//        .clk(clk),
//        .rst_n(rst_n),
//        .load_key(state == IDLE),
//        .next_round(state == ROUND),
//        .key_in(key),
//        .round_key(round_key),   // unused by datapath, wired for debug/waveform visibility
//        .next_key(next_key),     // <-- this is what ARK actually uses
//        .round(round)
//    );

//    sub_bytes sb (
//        .in(state_reg),
//        .sb_out(sb_out)
//    );

//    shift_row sr (
//        .in(sb_out),
//        .shift_out(sr_out)
//    );

//    mix_col mc (
//        .in(sr_out),
//        .out(mc_out)
//    );

//    prestate_matrix ark (
//        .in(mc_out),
//        .key(next_key),          // <-- was round_key; must be next_key
//        .psm_out(round_out)
//    );

// endmodule
// // module aes_ecb(
// //     input              clk,
// //     input              rst_n,
// //     // Control
// //     input              start,
// //     // Data
// //     input      [127:0] plaintext,
// //     input      [127:0] key,
// //     // Status
// //     output reg         busy,
// //     output reg         done,
// //     // Result
// //     output reg [127:0] ciphertext
// // );

// // localparam IDLE         = 4'd0;
// // localparam RND_SB_WAIT  = 4'd1;
// // localparam RND_NEXT     = 4'd2;
// // localparam FIN_SB_WAIT  = 4'd3;

// //     reg  [3:0]   state;
// //     reg  [127:0] state_reg;
// //     wire [3:0]   round;
// //     wire [127:0] round_key;
// //     wire [127:0] next_key;
// //     wire [127:0] sb_out;
// //     wire [127:0] sr_out;
// //     wire [127:0] mc_out;
// //     wire [127:0] round_out;

// //     // --- sub_bytes control/status ---
// //     reg          sb_start;
// //     wire         sb_busy;
// //     wire         sb_done;

// //     always @(posedge clk or negedge rst_n) begin
// //         if(!rst_n) begin
// //             state      <= IDLE;
// //             busy       <= 1'b0;
// //             done       <= 1'b0;
// //             state_reg  <= 128'd0;
// //             ciphertext <= 128'd0;
// //             sb_start   <= 1'b0;
// //         end
// //         else begin
// //             done     <= 1'b0;
// //             sb_start <= 1'b0;   // default: 1-cycle pulse only when explicitly asserted below

// //             case(state)
// //                 //---------------------------------------------------
// //                 IDLE: begin
// //                     if(start) begin
// //                         busy      <= 1'b1;
// //                         state_reg <= plaintext ^ key;
// //                         sb_start  <= 1'b1;      // kick off SubBytes for round 1
// //                         state     <= RND_SB_WAIT;
// //                     end
// //                 end
// //                 //---------------------------------------------------
// //                 RND_SB_WAIT: begin
// //                     if (sb_done) begin
// //                         // sb_out valid this cycle -> sr_out/mc_out/round_out
// //                         // are all combinationally valid too
// //                         state_reg <= round_out;    // SubBytes->ShiftRows->MixColumns->ARK(next_key)
// //                         state     <= RND_NEXT;
// //                     end
// //                 end
// //                 //---------------------------------------------------
// //                 RND_NEXT: begin
// //                     // one-cycle pulse to key_expansion (wired via state==RND_NEXT below)
// //                     if (round == 4'd8) begin
// //                         sb_start <= 1'b1;         // start SubBytes for the FINAL round
// //                         state    <= FIN_SB_WAIT;
// //                     end
// //                     else begin
// //                         sb_start <= 1'b1;         // start SubBytes for the next round
// //                         state    <= RND_SB_WAIT;
// //                     end
// //                 end
// //                 //---------------------------------------------------
// //                 FIN_SB_WAIT: begin
// //                     if (sb_done) begin
// //                         ciphertext <= sr_out ^ next_key; // SubBytes->ShiftRows->ARK(next_key=RK10), no MixColumns
// //                         done       <= 1'b1;
// //                         busy       <= 1'b0;
// //                         state      <= IDLE;
// //                     end
// //                 end
// //                 default: state <= IDLE;
// //             endcase
// //         end
// //     end

// //     // ---------------------------------------------------
// //     // Submodules
// //     // ---------------------------------------------------
// //     key_expansion key_scheduler(
// //         .clk(clk),
// //         .rst_n(rst_n),
// //         .load_key(state == IDLE),
// //         .next_round(state == RND_NEXT),   // now pulses once per completed round, not held high
// //         .key_in(key),
// //         .round_key(round_key),
// //         .next_key(next_key),
// //         .round(round)
// //     );

// //     sub_bytes sb (
// //         .clk(clk),
// //         .rst_n(rst_n),
// //         .start(sb_start),
// //         .in(state_reg),
// //         .sb_out(sb_out),
// //         .busy(sb_busy),
// //         .done(sb_done)
// //     );

// //     shift_row sr (
// //         .in(sb_out),
// //         .shift_out(sr_out)
// //     );
// //     mix_col mc (
// //         .in(sr_out),
// //         .out(mc_out)
// //     );
// //     prestate_matrix ark (
// //         .in(mc_out),
// //         .key(next_key),
// //         .psm_out(round_out)
// //     );
// // endmodule