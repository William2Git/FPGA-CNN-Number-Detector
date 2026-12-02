module vga_test_top (
    input  wire       CLOCK_50,
    input  wire [9:0] SW,
    input  wire [0:0] KEY,
    output wire [9:0] LEDR,
    output wire [7:0] VGA_R,
    output wire [7:0] VGA_G,
    output wire [7:0] VGA_B,
    output wire       VGA_HS,
    output wire       VGA_VS,
    output wire       VGA_BLANK_N,
    output wire       VGA_SYNC_N,
    output wire       VGA_CLK
);

    assign LEDR = SW;

    // 8x8 digit bitmaps (0..9) in pure Verilog -- no ROM IP needed for testing
    reg [63:0] digit_bitmap;
    always @(*) begin
        case (SW[3:0])
            4'd0: digit_bitmap = 64'b00111100_01100110_01100110_01100110_01100110_01100110_01100110_00111100;
            4'd1: digit_bitmap = 64'b00011000_00111000_01111000_00011000_00011000_00011000_00011000_01111110;
            4'd2: digit_bitmap = 64'b00111100_01100110_00000110_00001100_00011000_00110000_01100000_01111110;
            4'd3: digit_bitmap = 64'b00111100_01100110_00000110_00011100_00000110_00000110_01100110_00111100;
            4'd4: digit_bitmap = 64'b00001100_00011100_00101100_01001100_01111110_00001100_00001100_00001100;
            4'd5: digit_bitmap = 64'b01111110_01100000_01100000_01111100_00000110_00000110_01100110_00111100;
            4'd6: digit_bitmap = 64'b00111100_01100110_01100000_01111100_01100110_01100110_01100110_00111100;
            4'd7: digit_bitmap = 64'b01111110_01100110_00000110_00001100_00011000_00011000_00011000_00011000;
            4'd8: digit_bitmap = 64'b00111100_01100110_01100110_00111100_01100110_01100110_01100110_00111100;
            4'd9: digit_bitmap = 64'b00111100_01100110_01100110_00111110_00000110_00000110_01100110_00111100;
            default: digit_bitmap = 64'd0;
        endcase
    end

    // Counter sweeps 2048 pixels: 0..1023 = Input box, 1024..2047 = Output box
    // SW[9] = 0 -> leaves boxes empty so you can verify background.mif alone
    // SW[9] = 1 -> draws digit SW[3:0] inside both boxes whenever KEY[0] is pressed
    reg [11:0] draw_cnt;
    always @(posedge CLOCK_50) begin
        if (!KEY[0])
            draw_cnt <= 12'd0;
        else if (SW[9] && (draw_cnt < 12'd2048))
            draw_cnt <= draw_cnt + 12'd1;
    end

    wire       drawing   = SW[9] && (draw_cnt < 12'd2048);
    wire       is_output = draw_cnt[10]; // 0 = green Input box, 1 = red Output box
    wire [4:0] dx        = draw_cnt[4:0];
    wire [4:0] dy        = draw_cnt[9:5];
    wire [5:0] px_idx    = {dy[4:2], dx[4:2]};
    wire       px_on     = digit_bitmap[6'd63 - px_idx];

    wire [7:0] vga_x     = (is_output ? 8'd104 : 8'd24) + {3'b0, dx};
    wire [6:0] vga_y     = 7'd48 + {2'b0, dy};
    wire [8:0] vga_color = px_on ? 9'b111_111_111 : 9'b000_000_000;

    vga_adapter VGA (
        .resetn      (KEY[0]),
        .clock       (CLOCK_50),
        .color       (vga_color),
        .x           (vga_x),
        .y           (vga_y),
        .write       (drawing),
        .VGA_R       (VGA_R),
        .VGA_G       (VGA_G),
        .VGA_B       (VGA_B),
        .VGA_HS      (VGA_HS),
        .VGA_VS      (VGA_VS),
        .VGA_BLANK_N (VGA_BLANK_N),
        .VGA_SYNC_N  (VGA_SYNC_N),
        .VGA_CLK     (VGA_CLK)
    );
    defparam VGA.RESOLUTION       = "160x120";
    defparam VGA.COLOR_DEPTH      = 9;
    defparam VGA.BACKGROUND_IMAGE = "vga/background.mif";

endmodule