module maxpool_2x2 (A, B, C, D, result);

	input signed [15:0] A, B, C, D;
	output signed [15:0] result;
	wire signed [15:0] max1, max2;

	assign max1 = (A > B) ? A : B;
	assign max2 = (C > D) ? C : D;
	assign result = (max1 > max2) ? max1 : max2;

endmodule