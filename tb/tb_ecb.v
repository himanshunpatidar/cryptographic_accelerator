`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/11/2026 05:50:20 PM
// Design Name: 
// Module Name: tb_ecb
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


module tb_ecb;
reg         clk;
reg         rst_n;
reg         start;

reg  [127:0] plaintext;
reg  [127:0] key;

wire        done;
wire [127:0] ciphertext;

localparam EXPECTED =
    128'h69c4e0d86a7b0430d8cdb78070b4c55a;

aes_ecb dut (
    .clk(clk),
    .rst_n(rst_n),
    .start(start),
    .plaintext(plaintext),
    .key(key),
    .done(done),
    .ciphertext(ciphertext)
);

//////////////////////////////////////////////////////////
// Clock
//////////////////////////////////////////////////////////

initial
    clk = 0;

always #5 clk = ~clk;

//////////////////////////////////////////////////////////
// Test
//////////////////////////////////////////////////////////

initial begin

    rst_n = 0;
    start = 0;
    plaintext = 0;
    key = 0;

    #20;
    rst_n = 1;

    @(posedge clk);

    plaintext = 128'h00112233445566778899aabbccddeeff;
    key       = 128'h000102030405060708090a0b0c0d0e0f;

    start = 1;
    @(posedge clk);
    start = 0;

    wait(done);

    @(posedge clk);

    $display("------------------------------------------");
    $display("Plaintext : %h", plaintext);
    $display("Key       : %h", key);
    $display("Cipher    : %h", ciphertext);
    $display("Expected  : %h", EXPECTED);

    if(ciphertext == EXPECTED)
        $display("******** AES PASS ********");
    else
        $display("******** AES FAIL ********");

    $display("------------------------------------------");
    
    
     @(posedge clk);

    plaintext = 128'h00000000000000000000000000000000;
    key       = 128'h00000000000000000000000000000000;

    start = 1;
    @(posedge clk);
    start = 0;

    wait(done);

    @(posedge clk);
    $display("------------------------------------------");
    $display("Plaintext : %h", plaintext);
    $display("Key       : %h", key);
    $display("Cipher    : %h", ciphertext);
    
    
    #20;
    $finish;

end

//////////////////////////////////////////////////////////
// Monitor
//////////////////////////////////////////////////////////

initial begin

    $monitor("T=%0t State=%0d Round=%0d Start=%b Done=%b Cipher=%h",
             $time,
             dut.state,
             dut.round,
             start,
             done,
             ciphertext);

end

endmodule
