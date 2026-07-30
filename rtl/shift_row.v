`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/11/2026 03:01:18 PM
// Design Name: 
// Module Name: shift_row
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

module shift_row (
    input  [127:0] in,
    output [127:0] shift_out
);

assign shift_out = {
    in[127:120], // s0
    in[87:80],   // s5
    in[47:40],   // s10
    in[7:0],     // s15

    in[95:88],   // s4
    in[55:48],   // s9
    in[15:8],    // s14
    in[103:96],  // s3

    in[63:56],   // s8
    in[23:16],   // s13
    in[111:104], // s2
    in[71:64],   // s7

    in[31:24],   // s12
    in[119:112], // s1
    in[79:72],   // s6
    in[39:32]    // s11
};

endmodule