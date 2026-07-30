`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/11/2026 03:03:30 PM
// Design Name: 
// Module Name: gf_mul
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


module gf_mul(
    input [7:0] in,
    input [1:0] weight,
    output reg [7:0] out
);

  wire [7:0] xtime;

  assign xtime = (in[7]) ? ((in << 1) ^ 8'h1b) : (in << 1);

  always @(*) begin
    case (weight)
      2'b01:   out = in;  // 1
      2'b10:   out = xtime;  // 2
      2'b11:   out = xtime ^ in;  // 3
      default: out = 8'h00;
    endcase
  end
 

endmodule
