`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 07/11/2026 03:03:30 PM
// Design Name: 
// Module Name: s_box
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

module aes_sbox (
    input  wire [7:0] x,
    output wire [7:0] y
);

  wire g0, g1, g2, g3, g4, g5, g6, g7, g8, g9, g10, g11, g12, g13, g14, g15, g16, g17, g18, g19, g20, g21, g22, g23, g24, g25, g26, g27, g28, g29, g30, g31, r0, r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12, r13, r14, r15, r16, r17, r18, r19, r20, r21, r22, r23, r24, r25, r26, r27, r28, r29, r30, r31, r32, r33, r34, r35, r36, r37, r38, r39, r40, r41, r42, r43, r44, r45, r46, r47, r48, r49, r50, r51, r52, r53, r54, r55, r56, r57, r58, r59, r60, r61, r62, r63, t0, t1, t2, t3, t4, t5, t6, t7, t8, t9, t10, t11, t12, t13, t14, t15, t16, t17, t18, t19, t20, t21, t22, t23, t24, t25, t26, t27, t28, t29, t30, t31, t32, t33, t34, t35, t36, t37, t38, t39, t40, t41, t42, t43, t44, t45, t46, t47, t48, t49, t50, t51, t52, t53, t54, t55, t56, t57, t58, t59, t60, t61, t62, t63, t64, t65, t66, t67, t68, t69, t70, t71, t72, t73, t74, t75, t76, t77, t78, t79, t80;

  assign r5   = x[0];
  assign r33  = x[0];
  assign t0   = x[1] ^ x[7];
  assign t1   = x[4] ^ x[7];
  assign t2   = x[2] ^ x[4];
  assign t4   = x[2] ^ x[7];
  assign t8   = x[5] ^ x[6];
  assign r6   = t0;
  assign r12  = t1;
  assign r14  = t2;
  assign r16  = t4;
  assign r53  = t0;
  assign r59  = t1;
  assign r61  = t2;
  assign r63  = t4;
  assign t3   = t0 ^ t2;
  assign t9   = x[0] ^ t8;
  assign t15  = x[5] ^ t1;
  assign r0   = t3;
  assign r9   = t9;
  assign r37  = t9;
  assign r47  = t3;
  assign t5   = x[3] ^ t3;
  assign t10  = x[4] ^ t9;
  assign t12  = x[1] ^ t9;
  assign t13  = x[7] ^ t9;
  assign t19  = x[2] ^ t15;
  assign r4   = t10;
  assign r8   = t12;
  assign r10  = t13;
  assign r15  = t19;
  assign r43  = t19;
  assign r51  = t10;
  assign r55  = t12;
  assign r57  = t13;
  assign g2   = r4 & r5;
  assign g4   = r8 & r9;
  assign g7   = r14 & r15;
  assign t6   = x[2] ^ t5;
  assign t11  = t3 ^ t10;
  assign t16  = t5 ^ t15;
  assign r1   = t6;
  assign r2   = t11;
  assign r7   = t16;
  assign r29  = t6;
  assign r35  = t16;
  assign r49  = t11;
  assign g0   = r0 & r1;
  assign g3   = r6 & r7;
  assign t7   = x[0] ^ t6;
  assign t14  = t6 ^ t8;
  assign t17  = t9 ^ t16;
  assign t18  = t8 ^ t16;
  assign t21  = g4 ^ g7;
  assign r3   = t7;
  assign r11  = t17;
  assign r13  = t18;
  assign r17  = t14;
  assign r31  = t7;
  assign r39  = t17;
  assign r41  = t18;
  assign r45  = t14;
  assign g1   = r2 & r3;
  assign g5   = r10 & r11;
  assign g6   = r12 & r13;
  assign g8   = r16 & r17;
  assign t20  = g8 ^ g5;
  assign t22  = t16 ^ g6;
  assign t24  = g1 ^ t15;
  assign t35  = g2 ^ g8;
  assign t23  = g3 ^ t22;
  assign t25  = g7 ^ t24;
  assign t28  = x[1] ^ t20;
  assign t31  = g0 ^ t22;
  assign t36  = x[4] ^ t35;
  assign t26  = t0 ^ t23;
  assign t29  = t21 ^ t28;
  assign t32  = x[6] ^ t31;
  assign t37  = t25 ^ t36;
  assign r20  = t37;
  assign r23  = t29;
  assign t27  = t21 ^ t26;
  assign t30  = t26 ^ t28;
  assign t33  = t25 ^ t32;
  assign t38  = t32 ^ t36;
  assign r18  = t33;
  assign r19  = t27;
  assign r24  = t30;
  assign g9   = r18 & r19;
  assign t34  = t30 ^ g9;
  assign t39  = g9 ^ t38;
  assign r21  = t34;
  assign r22  = t39;
  assign g10  = r20 & r21;
  assign g11  = r22 & r23;
  assign t40  = g9 ^ g11;
  assign t41  = g10 ^ t38;
  assign t44  = t30 ^ g11;
  assign r25  = t40;
  assign r26  = t41;
  assign r32  = t44;
  assign r38  = t41;
  assign r50  = t44;
  assign r56  = t41;
  assign g12  = r24 & r25;
  assign g16  = r32 & r33;
  assign g19  = r38 & r39;
  assign g25  = r50 & r51;
  assign g28  = r56 & r57;
  assign t48  = t41 ^ t44;
  assign r40  = t48;
  assign r58  = t48;
  assign g20  = r40 & r41;
  assign g29  = r58 & r59;
  assign t42  = t34 ^ g12;
  assign t43  = t27 ^ g12;
  assign t57  = g19 ^ g16;
  assign r27  = t42;
  assign r28  = t43;
  assign r46  = t43;
  assign g13  = r26 & r27;
  assign g14  = r28 & r29;
  assign g23  = r46 & r47;
  assign t45  = t43 ^ t44;
  assign r30  = t45;
  assign r48  = t45;
  assign g15  = r30 & r31;
  assign g24  = r48 & r49;
  assign t46  = t37 ^ g13;
  assign r36  = t46;
  assign r54  = t46;
  assign g18  = r36 & r37;
  assign g27  = r54 & r55;
  assign t47  = t41 ^ t46;
  assign t50  = t45 ^ t46;
  assign t76  = g25 ^ g24;
  assign r34  = t47;
  assign r44  = t50;
  assign r52  = t47;
  assign r62  = t50;
  assign g17  = r34 & r35;
  assign g22  = r44 & r45;
  assign g26  = r52 & r53;
  assign g31  = r62 & r63;
  assign t49  = t43 ^ t47;
  assign t60  = g18 ^ t57;
  assign r42  = t49;
  assign r60  = t49;
  assign g21  = r42 & r43;
  assign g30  = r60 & r61;
  assign t55  = g18 ^ g17;
  assign t64  = g16 ^ g22;
  assign t51  = g29 ^ g30;
  assign t56  = g20 ^ g21;
  assign t62  = g14 ^ t55;
  assign t67  = g21 ^ t64;
  assign t52  = g23 ^ t51;
  assign t58  = g26 ^ t51;
  assign t69  = g14 ^ t56;
  assign t71  = g28 ^ t67;
  assign t53  = g24 ^ t52;
  assign t59  = g27 ^ t58;
  assign t72  = t58 ^ t71;
  assign t78  = g30 ^ t69;
  assign t54  = g15 ^ t53;
  assign t65  = t59 ^ t60;
  assign t73  = t53 ^ t55;
  assign t75  = t62 ^ t72;
  assign t79  = g31 ^ t78;
  assign t61  = t54 ^ t60;
  assign t63  = t54 ^ t62;
  assign t66  = t62 ^ t65 ^ 1'b1;
  assign t68  = t65 ^ t67 ^ 1'b1;
  assign t70  = t54 ^ t69 ^ 1'b1;
  assign t74  = t56 ^ t73;
  assign t77  = t75 ^ t76;
  assign t80  = t72 ^ t79 ^ 1'b1;


  // output

  assign y[0] = t66;
  assign y[1] = t68;
  assign y[2] = t77;
  assign y[3] = t61;
  assign y[4] = t63;
  assign y[5] = t80;
  assign y[6] = t70;
  assign y[7] = t74;

endmodule
