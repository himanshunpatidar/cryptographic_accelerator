`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/11/2026 03:01:18 PM
// Design Name: 
// Module Name: prestate_matrix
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

module prestate_matrix (
    input [127:0] in, key,
    output [127:0] psm_out
);
  assign psm_out = in ^ key;

endmodule
