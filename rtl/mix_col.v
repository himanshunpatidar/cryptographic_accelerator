`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/11/2026 03:01:18 PM
// Design Name: 
// Module Name: mix_col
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

module mix_col (
  input [127:0] in,
  output [127:0] out
);


//row 1  
  gfmul_element element15 (
      .row3(in[127:120]),
      .row2(in[119:112]),
      .row1(in[111:104]),
      .row0(in[103:96]),
      .element_out(out[127:120])
  );
  gfmul_element element14 (
      .row3(in[119:112]),
      .row2(in[111:104]),
      .row1(in[103:96]),
      .row0(in[127:120]),
      .element_out(out[119:112])
  );
  gfmul_element element13 (
      .row3(in[111:104]),
      .row2(in[103:96]),
      .row1(in[127:120]),
      .row0(in[119:112]),
      .element_out(out[111:104])
  );
  gfmul_element element12 (
      .row3(in[103:96]),
      .row2(in[127:120]),
      .row1(in[119:112]),
      .row0(in[111:104]),
      .element_out(out[103:96])
  );
 // row2
  gfmul_element element11 (
      .row3(in[95:88]),
      .row2(in[87:80]),
      .row1(in[79:72]),
      .row0(in[71:64]),
      .element_out(out[95:88])
  );
  gfmul_element element10 (
      .row3(in[87:80]),
      .row2(in[79:72]),
      .row1(in[71:64]),
      .row0(in[95:88]),
      .element_out(out[87:80])
  );
  gfmul_element element9 (
      .row3(in[79:72]),
      .row2(in[71:64]),
      .row1(in[95:88]),
      .row0(in[87:80]),
      .element_out(out[79:72])
  );
  gfmul_element element8 (
      .row3(in[71:64]),
      .row2(in[95:88]),
      .row1(in[87:80]),
      .row0(in[79:72]),
      .element_out(out[71:64])
  );

//row3
  gfmul_element element7 (
      .row3(in[63:56]),
      .row2(in[55:48]),
      .row1(in[47:40]),
      .row0(in[39:32]),
      .element_out(out[63:56])
  );
  gfmul_element element6 (
      .row3(in[55:48]),
      .row2(in[47:40]),
      .row1(in[39:32]),
      .row0(in[63:56]),
      .element_out(out[55:48])
  );
  gfmul_element element5 (
      .row3(in[47:40]),
      .row2(in[39:32]),
      .row1(in[63:56]),
      .row0(in[55:48]),
      .element_out(out[47:40])
  );
  gfmul_element element4 (
      .row3(in[39:32]),
      .row2(in[63:56]),
      .row1(in[55:48]),
      .row0(in[47:40]),
      .element_out(out[39:32])
  );

// row 4
  gfmul_element element3 (
      .row3(in[31:24]),
      .row2(in[23:16]),
      .row1(in[15:8]),
      .row0(in[7:0]),
      .element_out(out[31:24])
  );
  gfmul_element element2 (
      .row3(in[23:16]),
      .row2(in[15:8]),
      .row1(in[7:0]),
      .row0(in[31:24]),
      .element_out(out[23:16])
  );
  gfmul_element element1 (
      .row3(in[15:8]),
      .row2(in[7:0]),
      .row1(in[31:24]),
      .row0(in[23:16]),
      .element_out(out[15:8])
  );
  gfmul_element element0 (
      .row3(in[7:0]),
      .row2(in[31:24]),
      .row1(in[23:16]),
      .row0(in[15:8]),
      .element_out(out[7:0])
  );

endmodule

