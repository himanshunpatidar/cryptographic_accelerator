`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/11/2026 03:35:32 PM
// Design Name: 
// Module Name: gfmul_element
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


module gfmul_element (
    input [7:0] row3, row2, row1, row0,
    output [7:0] element_out
);

  wire [7:0] m3, m2, m1, m0;

  gf_mul n3 (
      .in(row3),
      .weight(2'b10),
      .out(m3)
  );
  gf_mul n2 (
      .in(row2),
      .weight(2'b11),
      .out(m2)
  );
  gf_mul n1 (
      .in(row1),
      .weight(2'b01),
      .out(m1)
  );
  gf_mul n0 (
      .in(row0),
      .weight(2'b01),
      .out(m0)
  );


  assign element_out = m3 ^ m2 ^ m1 ^ m0;

endmodule

