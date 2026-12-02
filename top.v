module top(SW, LEDR, HEX0, KEY, CLOCK_50, 
	VGA_R, VGA_G, VGA_B, VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK);
	input [9:0] SW;
	output [9:0] LEDR;
	output [6:0] HEX0;
	input CLOCK_50;
	
	output [7:0] VGA_R;
	output [7:0] VGA_G;
	output [7:0] VGA_B;
	output VGA_HS;
	output VGA_VS;
	output VGA_BLANK_N;
	output VGA_SYNC_N;
	output VGA_CLK;

	//switch control which image in the image ROM we want to access
	wire [9:0] baseImg_addr;
	assign baseImg_addr = SW[9:0];
	
	//KEY[0] is used for reset
	input [0:0]KEY;
	//store all image pixels, to use whenever
	reg [1023:0] image;
	
	// 16 bit address because 5 bits to count, upper 10 bits as multiple of 64
	wire [15:0] img_addr;
	// VALUE OF ONE PIXEL
	// 8-bit pixel value (0 to 255) from image_rom, represented by two HEXADECIMAL in image.mif
	wire [7:0] rom_pixel;
	//16 bit signed Q8.8 pixel (0 to 0.9961)
	wire signed [15:0] pixel_q8_8;

	//instantiate image_rom block, it can only retrieve 1 address per clock cycle
	//image block has 1-cycle ROM read latency; after you read on a clock edge, the corresponding
	//data only appears at the output on the next clock edge
	// thus we need 65 clock cycles to retrieve 64 pixels
	image_rom u_image_rom (
		 .address (img_addr),
		 .clock   (CLOCK_50),
		 .q       (rom_pixel)
	);
	// convert 8-bit pixel to 16 bit signed Q8.8
	assign pixel_q8_8 = {8'b0, rom_pixel};
	reg [6:0] img_counter;
	
	//image address depends on counter
	//everytime counter changes, we call different address, stored into pixel_q8_8
	//baseImg_addr effects which image we select
	//this works b/c 64 is 1 at the 7th bit (bit[6]), 
	assign img_addr = {baseImg_addr, img_counter[5:0]}; 
	assign LEDR[9:0] = SW[9:0];
	
	always @ (posedge CLOCK_50)begin
		if(~KEY[0]) img_counter <= 7'd0;
		//count to 65, because we data only appears at output on the next clock edge
		else if(img_counter < 7'd65)begin
			//allows the memory block to retrieve pixels from addresses 0-63
			
			//+: is indexed part-select operator
			//[starting index +: width]
			
			//counter =0: nothing happens, counter =1: write to [15:0]
			//counter = 64: write to [1023:1008]
			//storing into image happens one clock cycle after we retrieve the memory from address
			//this staggering lets pixel_q8_8 actually have the memory value 
			//(because storage happens after one clock cycle)
			if(img_counter>7'd0) image[(img_counter-7'd1)*16 +: 16] <= pixel_q8_8;
			img_counter <= img_counter + 7'd1;
			//once counter reaches 65, we know the output is stored
		end
	end
		
	// CONVOLUTION //
	
	//instantiate convolution module with image values
	//output 6x6 feature map
	
	//Combinational circuit
	reg enable = 1'b0;
	wire [575:0] tempMap_6x6;
	reg [575:0] map1_6x6, map2_6x6, map3_6x6, map4_6x6;
	wire [35:0] finished;
	reg [2:0] conv_counter = 3'd0;
	
	reg [8:0] baseweight_addr = 9'd0;
	convolution c1 (
		.image(image),
		.baseweight_addr(baseweight_addr),
		.enable(enable),
		.CLOCK_50(CLOCK_50),
		.featureMap(tempMap_6x6),
		.finished(finished)
	);
	
	always @(*) begin
		case(conv_counter)
			3'd0: baseweight_addr = 9'd0;
			3'd1: baseweight_addr = 9'd9;
			3'd2: baseweight_addr = 9'd18;
			3'd3: baseweight_addr = 9'd27;
			default: baseweight_addr = 9'd0;
		endcase
	end
	
	//depending on which convolution it is, we store it in the correct place
	//toggle enable to trigger the retrieving of new parameters for new convolutions
	//reset the finished signal
	always @(posedge CLOCK_50)begin
		if(~KEY[0]) begin
			conv_counter <= 3'd0;
			enable <= 1'b0;
		end
		//convolutions are done
		else if(conv_counter == 3'd4) enable <= 1'b0;
		else if(enable && finished == 36'd0)begin
			//finished resets to decimal 1 in convolution module on next clock edge
			enable <= 1'b0;
			case(conv_counter)
				3'd0: begin
					map1_6x6 <= tempMap_6x6;
					conv_counter <= conv_counter +1;
				end
				3'd1: begin
					map2_6x6 <= tempMap_6x6;
					conv_counter <= conv_counter +1;
				end
				3'd2: begin
					map3_6x6 <= tempMap_6x6;
					conv_counter <= conv_counter +1;
				end
				3'd3: begin
					map4_6x6 <= tempMap_6x6;
					conv_counter <= conv_counter +1;
				end
				default: ;
			endcase
		end
		//only enable convolution when image is done loading and it is not being reset
		else if(img_counter == 7'd65 && KEY[0]) enable <= 1'b1;
		else enable <= 1'b0;
	end
	
	// MAX POOLING 
	//instantiate max pooling module with 6x6 feature map
	//output 3x3 feature map
	
	wire [143:0] pool1_3x3, pool2_3x3, pool3_3x3, pool4_3x3;
	maxpool mpool1(
		.featureMap(map1_6x6),
		.out3x3(pool1_3x3)
	);
	maxpool mpool2(
		.featureMap(map2_6x6),
		.out3x3(pool2_3x3)
	);
	maxpool mpool3(
		.featureMap(map3_6x6),
		.out3x3(pool3_3x3)
	);
	maxpool mpool4(
		.featureMap(map4_6x6),
		.out3x3(pool4_3x3)
	);
	
	//FLATTENING
	wire [575:0] flatten;
	assign flatten = {pool4_3x3, pool3_3x3, pool2_3x3, pool1_3x3};
	
	
	//instantiate fully connected module
	wire fc_enable;
	wire fc_finished;
	wire fc_weights_ready;

	wire [3:0] prediction;
	wire [399:0] fc_scores;

	reg [2:0] pool_wait_counter;
//now fc_enable at 6 not 4, extra time to stable
always @(posedge CLOCK_50) begin
    if (!KEY[0])
        pool_wait_counter <= 0;

    else if (conv_counter != 3'd4)
        pool_wait_counter <= 0;

    else if (pool_wait_counter < 3'd6)
        pool_wait_counter <= pool_wait_counter + 1'b1;
end

assign fc_enable = (conv_counter == 3'd4) && (pool_wait_counter == 3'd6);
	fc fc1(.CLOCK_50(CLOCK_50),
			.reset_n(KEY[0]),
			.enable(fc_enable),
			.flattened(flatten),
			.prediction(prediction),
			.finished(fc_finished),
			.weights_ready(fc_weights_ready),
			.scores_out(fc_scores));

	reg [6:0] hex_digit;
	always @(*) begin
		 case (prediction)
			  0: hex_digit = 7'b1000000;
			  1: hex_digit = 7'b1111001;
			  2: hex_digit = 7'b0100100;
			  3: hex_digit = 7'b0110000;
			  4: hex_digit = 7'b0011001;
			  5: hex_digit = 7'b0010010;
			  6: hex_digit = 7'b0000010;
			  7: hex_digit = 7'b1111000;
			  8: hex_digit = 7'b0000000;
			  9: hex_digit = 7'b0010000;
			  default: hex_digit = 7'b1111111;
		 endcase
	end

	assign HEX0 = (KEY[0] && fc_finished) ? hex_digit : 7'b1111111;

	//instantiate vga to draw the input image and the output guess
	
	//check if image counter is = 65 to start drawing input
	//check fc_finished to start drawing output
	// ROM storing 8x8 digit templates (WIDTH=8, DEPTH=1024, initialized with vga/guesses.mif)
	wire [9:0] guess_rom_addr;
	wire [7:0] guess_rom_pixel;

	guesses_rom u_guesses_rom (
	  .address (guess_rom_addr),
	  .clock   (CLOCK_50),
	  .q       (guess_rom_pixel)
	);

	//counters for input box (1024 pixels) and output box (1024 pixels + 1 ROM cycle)
	//1024 pixels because we draw 32x32 square, which is 8x8 scaled by 4
	reg [10:0] in_draw_cnt;
	reg [10:0] out_draw_cnt;

	//drawing input is one after image is loaded and when input image is not done drawing
	wire drawing_input  = (img_counter == 7'd65) && (in_draw_cnt < 11'd1024);
	//drawing output is one after input image is done drawing and fc is done
	wire drawing_output = (in_draw_cnt == 11'd1024) && fc_finished && (out_draw_cnt <= 11'd1024);

	always @(posedge CLOCK_50) begin
	  if (!KEY[0]) begin
			in_draw_cnt  <= 11'd0;
			out_draw_cnt <= 11'd0;
	  end
	  else if (drawing_input) begin
			in_draw_cnt <= in_draw_cnt + 11'd1;
	  end
	  else if (drawing_output) begin
			out_draw_cnt <= out_draw_cnt + 11'd1;
	  end
	end

	//input Box Coordinate & Color Lookup (reads directly from reg [1023:0] image)
	wire [4:0] in_dx = in_draw_cnt[4:0]; //we only need to move 32 in x direction
	wire [4:0] in_dy = in_draw_cnt[9:5]; //we only need to move 32 in y direction
	wire [5:0] in_pixel_idx = {in_dy[4:2], in_dx[4:2]};//direct index in 8x8 image // (dy/4)*8 + (dx/4)
	wire [15:0] in_pixel_q8_8 = image[in_pixel_idx*16 +: 16]; 
	wire [2:0] in_gray3 = in_pixel_q8_8[7:5];//first 3 bits of each 8x8 pixel

	//output Guess Box Coordinate & Color Lookup (1-cycle ROM latency alignment)
	wire [10:0] out_prev_cnt = out_draw_cnt - 11'd1;
	wire [4:0] out_dx = out_prev_cnt[4:0]; //we only need 32 in x direction 
	wire [4:0] out_dy = out_prev_cnt[9:5]; //we only need 32 in y direction
	assign guess_rom_addr = {prediction, out_draw_cnt[9:7], out_draw_cnt[4:2]};
	wire [2:0]  out_gray3 = guess_rom_pixel[7:5];

	//mux into vga_adapter
	reg [7:0] vga_x;
	reg [6:0] vga_y;
	reg [8:0] vga_color;
	reg vga_write;

	always @(*) begin
	  if (drawing_input) begin
			//input drawing x from 24 to 55 
			vga_x = 8'd24 + {3'b0, in_dx};
			//input drawing y from 48 to 79
			vga_y = 7'd48 + {2'b0, in_dy};
			vga_color = {in_gray3, in_gray3, in_gray3};
			vga_write = 1'b1;
	  end
	  else if (drawing_output && (out_draw_cnt > 11'd0)) begin
			//output drawing x from 104 to 135
			vga_x = 8'd104 + {3'b0, out_dx};
			//output drawing y from 48 to 79
			vga_y = 7'd48  + {2'b0, out_dy};
			vga_color = {out_gray3, out_gray3, out_gray3};
			vga_write = 1'b1;
	  end
	  else begin
			vga_x = 8'd0;
			vga_y = 7'd0;
			vga_color = 9'd0;
			vga_write = 1'b0;
	  end
	end

	
	vga_adapter VGA (
	  .resetn (KEY[0]),
	  .clock (CLOCK_50),
	  .color (vga_color),
	  .x (vga_x),
	  .y (vga_y),
	  .write (vga_write),
	  .VGA_R (VGA_R),
	  .VGA_G (VGA_G),
	  .VGA_B (VGA_B),
	  .VGA_HS (VGA_HS),
	  .VGA_VS (VGA_VS),
	  .VGA_BLANK_N (VGA_BLANK_N),
	  .VGA_SYNC_N (VGA_SYNC_N),
	  .VGA_CLK (VGA_CLK)
	);
	defparam VGA.RESOLUTION = "160x120";
	defparam VGA.COLOR_DEPTH = 9;
	defparam VGA.BACKGROUND_IMAGE = "vga/background.mif";

endmodule