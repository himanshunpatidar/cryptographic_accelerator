`timescale 1ns / 1ps
module key_expansion (
    input clk,
    input rst_n,
    input load_key,
    input next_round,
    input [127:0] key_in,
    output [127:0] round_key,
    output [127:0] next_key,
    output reg [3:0] round
);
    reg [127:0] key_reg;
    reg [7:0] rcon;
    wire [7:0] sw0, sw1, sw2, sw3;
    wire [31:0] w0, w1, w2, w3;
    wire [31:0] g_out;

always @(*) begin
    case(round)
        4'd0: rcon = 8'h01;
        4'd1: rcon = 8'h02;
        4'd2: rcon = 8'h04;
        4'd3: rcon = 8'h08;
        4'd4: rcon = 8'h10;
        4'd5: rcon = 8'h20;
        4'd6: rcon = 8'h40;
        4'd7: rcon = 8'h80;
        4'd8: rcon = 8'h1B;
        4'd9: rcon = 8'h36;
        default: rcon = 8'h00;
    endcase
end

always @(posedge clk or negedge rst_n) begin
    if(!rst_n)
    begin
        key_reg <= 128'd0;
        round   <= 4'd0;
    end
    else if(load_key)
    begin
        key_reg <= key_in;
        round   <= 0;
    end
    else if(next_round)
    begin
        key_reg <= {w0,w1,w2,w3};
        round   <= round + 1;
    end
end

    aes_sbox n0 ( .x(key_reg[31:24]), .y(sw0) );
    aes_sbox n1 ( .x(key_reg[23:16]), .y(sw1) );
    aes_sbox n2 ( .x(key_reg[15:8]),  .y(sw2) );
    aes_sbox n3 ( .x(key_reg[7:0]),   .y(sw3) );

    assign g_out = {sw1 ^ rcon, sw2, sw3, sw0};

    assign w0 = key_reg[127:96] ^ g_out;
    assign w1 = key_reg[95:64]  ^ w0;
    assign w2 = key_reg[63:32]  ^ w1;
    assign w3 = key_reg[31:0]   ^ w2;

    assign round_key = key_reg;
    assign next_key  = {w0,w1,w2,w3};

endmodule