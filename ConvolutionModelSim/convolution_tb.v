`timescale 1ns/1ps

module convolution_tb;
	reg [1023:0] image;
	reg [8:0] baseweight_addr;
	reg enable;
	reg CLOCK_50;

	wire [575:0] featureMap;
	wire [35:0] finished;

	//display imageCounter, row and col of sliding window, all 9 image pixels
	//all 9 weights, the bias and the relu output
	wire [3:0] state_counter = dut.imageCounter;
	wire [2:0] win_row = dut.row;
	wire [2:0] win_col = dut.col;
	wire signed [15:0] p1 = dut.pixel1, p2 = dut.pixel2, p3 = dut.pixel3;
	wire signed [15:0] p4 = dut.pixel4, p5 = dut.pixel5, p6 = dut.pixel6;
	wire signed [15:0] p7 = dut.pixel7, p8 = dut.pixel8, p9 = dut.pixel9;
	wire signed [15:0] w1 = dut.weights[15:0], w2 = dut.weights[31:16], w3 = dut.weights[47:32];
	wire signed [15:0] w4 = dut.weights[63:48], w5 = dut.weights[79:64], w6 = dut.weights[95:80];
	wire signed [15:0] w7 = dut.weights[111:96], w8 = dut.weights[127:112], w9 = dut.weights[143:128];
	wire signed [15:0] bias = dut.bias;
	wire signed [15:0] relu_out = dut.relu_out;

	integer idx, r, c, cycle_count;
	reg signed [15:0] cell_val;

	convolution dut (
	  .image(image),
	  .baseweight_addr(baseweight_addr),
	  .enable(enable),
	  .CLOCK_50(CLOCK_50),
	  .featureMap(featureMap),
	  .finished(finished)
	);

	//50 MHz clock (20 ns period)
	initial begin
	  CLOCK_50 = 1'b0;
	  forever #10 CLOCK_50 = ~CLOCK_50;
	end

	//automatically save waveform file to ModelSim folder
	initial begin
	  $dumpfile("convolution_wave.vcd");
	  $dumpvars(0, convolution_tb);
	end

	//fill all 64 pixels of the 8x8 image with one Q8.8 value
	task fill_image;
	  input [15:0] pixel_val;
	  begin
			for (idx = 0; idx < 64; idx = idx + 1) begin
				 image[idx*16 +: 16] = pixel_val;
			end
	  end
	endtask

	//reset convolution, load weights (12 cycles), and compute 6x6 map (36 cycles)
	task run_filter;
	  input [8:0] start_addr;
	  begin
			@(negedge CLOCK_50);
			enable = 1'b0;
			baseweight_addr = start_addr;
			repeat (2) @(posedge CLOCK_50);

			@(negedge CLOCK_50);
			enable = 1'b1;
			cycle_count = 0;

			while (finished != 36'd0 && cycle_count < 100) begin
				 @(posedge CLOCK_50);
				 cycle_count = cycle_count + 1;
			end
			#1;

			if (finished != 36'd0)
				 $display("ERROR: Timeout! finished = %h", finished);
			else
				 $display("Done baseweight_addr = %0d in %0d cycles", start_addr, cycle_count);
	  end
	endtask

	//print the 6x6 featureMap in hex and Q8.8 float (signed_val / 256.0)
	task print_map;
	  begin
			for (r = 0; r < 6; r = r + 1) begin
				 $write("Row %0d: ", r);
				 for (c = 0; c < 6; c = c + 1) begin
					  cell_val = featureMap[(r*6 + c)*16 +: 16];
					  $write("%04h (%6.3f) ", cell_val, $itor($signed(cell_val)) / 256.0);
				 end
				 $write("\n");
			end
			$write("\n");
	  end
	endtask

	initial begin
	  enable = 1'b0;
	  baseweight_addr = 9'd0;
	  fill_image(16'h0000);
	  repeat (3) @(posedge CLOCK_50);

	  //TEST 1 (Edge Case): All-zero image -> tests bias & ReLU negative clamping
	  //Compare: All 36 outputs must equal max(0, weights.mif[36])
	  $display("--- TEST 1: All-Zero Image (Filter 1, addr 0) ---");
	  fill_image(16'h0000);
	  run_filter(9'd0);
	  print_map();

	  //TEST 2 (Normal Case): Uniform 0.5 image (16'h0080) across all 4 filters
	  //Compare: Each filter produces a uniform 6x6 grid = max(0, 0.5 * sum(w1..w9) + bias)
	  $display("--- TEST 2: Uniform 0.5 Image Across Filters 1 to 4 ---");
	  fill_image(16'h0080);

	  $display("Filter 1 (base_addr = 0):");
	  run_filter(9'd0);
	  print_map();

	  $display("Filter 2 (base_addr = 9):");
	  run_filter(9'd9);
	  print_map();

	  $display("Filter 3 (base_addr = 18):");
	  run_filter(9'd18);
	  print_map();

	  $display("Filter 4 (base_addr = 27):");
	  run_filter(9'd27);
	  print_map();

	  //TEST 3 (Spatial Boundary Case): Top-left [0][0] = 1.0 and bottom-right [7][7] = 1.0
	  //Compare: Only Row 0 Col 0 (uses w1) and Row 5 Col 5 (uses w9) differ from Test 1
	  $display("--- TEST 3: Corner Pixels [0][0] & [7][7] = 1.0 (Filter 1) ---");
	  fill_image(16'h0000);
	  image[(0*8 + 0)*16 +: 16] = 16'h0100;
	  image[(7*8 + 7)*16 +: 16] = 16'h0100;
	  run_filter(9'd0);
	  print_map();

	  //TEST 4 (Stress / Reset Case): Max brightness 16'h00FF + mid-run enable reset
	  //Compare: Recovers cleanly in 48 cycles after interrupting mid-run
	  $display("--- TEST 4: Max Brightness 00FF + Mid-Run Reset (Filter 1) ---");
	  fill_image(16'h00FF);
	  @(negedge CLOCK_50);
	  baseweight_addr = 9'd0;
	  enable = 1'b1;
	  repeat (20) @(posedge CLOCK_50);

	  run_filter(9'd0);
	  print_map();

	  $display("All tests finished.");
	  $stop;
	end
endmodule