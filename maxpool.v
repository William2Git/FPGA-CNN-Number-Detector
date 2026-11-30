module maxpool (featureMap, out3x3);
	input [575:0] featureMap;
	output [143:0] out3x3;
	
	wire [15:0] featureMap_6x6 [0:5][0:5];
	genvar r, c;
	
	generate
		for (r = 0; r<6; r = r+1)begin: unpack_row
			for (c = 0; c<6; c = c+1)begin: unpack_col
				assign featureMap_6x6[r][c] = featureMap[(r*6 + c)*16+:16];
			end
		end
	endgenerate
	
	//when anything changes to the featureMap, do max pooling instantly

	maxpool_2x2 mp1 (
		.A (featureMap_6x6[0][0]),
		.B (featureMap_6x6[0][1]),
		.C (featureMap_6x6[1][0]),
		.D (featureMap_6x6[1][1]),
		.result (out3x3[0+:16])
	);
	
	maxpool_2x2 mp2 (
		.A (featureMap_6x6[0][2]),
		.B (featureMap_6x6[0][3]),
		.C (featureMap_6x6[1][2]),
		.D (featureMap_6x6[1][3]),
		.result (out3x3[16+:16])
	);
	
	maxpool_2x2 mp3 (
		.A (featureMap_6x6[0][4]),
		.B (featureMap_6x6[0][5]),
		.C (featureMap_6x6[1][4]),
		.D (featureMap_6x6[1][5]),
		.result (out3x3[32+:16])
	);
	
	maxpool_2x2 mp4 (
		.A (featureMap_6x6[2][0]),
		.B (featureMap_6x6[2][1]),
		.C (featureMap_6x6[3][0]),
		.D (featureMap_6x6[3][1]),
		.result (out3x3[48+:16])
	);
	
	maxpool_2x2 mp5 (
		.A (featureMap_6x6[2][2]),
		.B (featureMap_6x6[2][3]),
		.C (featureMap_6x6[3][2]),
		.D (featureMap_6x6[3][3]),
		.result (out3x3[64+:16])
	);
	
	maxpool_2x2 mp6 (
		.A (featureMap_6x6[2][4]),
		.B (featureMap_6x6[2][5]),
		.C (featureMap_6x6[3][4]),
		.D (featureMap_6x6[3][5]),
		.result (out3x3[80+:16])
	);
	
	maxpool_2x2 mp7 (
		.A (featureMap_6x6[4][0]),
		.B (featureMap_6x6[4][1]),
		.C (featureMap_6x6[5][0]),
		.D (featureMap_6x6[5][1]),
		.result (out3x3[96+:16])
	);
	
	maxpool_2x2 mp8 (
		.A (featureMap_6x6[4][2]),
		.B (featureMap_6x6[4][3]),
		.C (featureMap_6x6[5][2]),
		.D (featureMap_6x6[5][3]),
		.result (out3x3[112+:16])
	);
	
	maxpool_2x2 mp9 (
		.A (featureMap_6x6[4][4]),
		.B (featureMap_6x6[4][5]),
		.C (featureMap_6x6[5][4]),
		.D (featureMap_6x6[5][5]),
		.result (out3x3[128+:16])
	);

endmodule