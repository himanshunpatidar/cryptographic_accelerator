`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/11/2026 09:12:21 PM
// Design Name: 
// Module Name: ghash_engine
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



module ghash_engine (
    input  clk,
    input  rst_n,
    input  start,
    input  [127:0] x,     // multiplicand 
    input  [127:0] h,     // hash subkey H = AES_encrypt(key, 128'h0)
    output reg [127:0] z, // result: x . h  in GF(2^128)
    output reg done
);


  reg [127:0] z_tmp;
  reg [127:0] v_tmp;

  integer i;


  localparam [127:0] R = 128'he1000000000000000000000000000000;

  reg [127:0] v;
  reg [  7:0] bit_cnt;
  reg         running;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      z       <= 128'h0;
      v       <= 128'h0;
      bit_cnt <= 8'h0;
      running <= 1'b0;
      done    <= 1'b0;
    end else if (start && !running) begin
      z       <= 128'h0;
      v       <= h;
      bit_cnt <= 8'h0;
      running <= 1'b1;
      done    <= 1'b0;
    end else if (running) begin

      z_tmp = z;
      v_tmp = v;

      for (i = 0; i < 4; i = i + 1) begin

        if (x[127-(bit_cnt+i)]) z_tmp = z_tmp ^ v_tmp;

        if (v_tmp[0]) v_tmp = (v_tmp >> 1) ^ R;
        else v_tmp = v_tmp >> 1;
      end

      z <= z_tmp;
      v <= v_tmp;

      if (bit_cnt == 8'd128) begin
        running <= 1'b0;
        done    <= 1'b1;
      end
      bit_cnt <= bit_cnt +8'd4;


    end else begin
      done <= 1'b0;
    end
  end

endmodule
