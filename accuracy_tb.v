`timescale 1ns/1ps
module accuracy_tb;
    localparam N = 360;
    localparam TIMEOUT_CYCLES = 10000;
    reg CLOCK_50 = 0;
    reg [9:0] SW = 0;
    reg [0:0] KEY = 0;
    wire [9:0] LEDR;
    wire [6:0] HEX0;
    reg [7:0] expected [0:N-1]; // upper nibble: actual label; lower: PyTorch prediction
    integer i, cycles, errors, correct, pytorch_correct, timeouts, file;
    integer observed;
    top dut (.SW(SW), .LEDR(LEDR), .HEX0(HEX0), .KEY(KEY), .CLOCK_50(CLOCK_50));
    always #10 CLOCK_50 = ~CLOCK_50;

    initial begin
        $readmemh("expected_predictions.hex", expected);
        pytorch_correct = 0;
        for (i = 0; i < N; i = i + 1) begin
            if ((^expected[i] === 1'bx) || expected[i][7:4] > 9 || expected[i][3:0] > 9) begin
                $display("ERROR: Missing/invalid reference at index %0d", i);
                $finish;
            end
            if (expected[i][7:4] == expected[i][3:0]) pytorch_correct = pytorch_correct + 1;
        end
        errors = 0;
        correct = 0;
        timeouts = 0;
        file = $fopen("verilog_results.csv", "w");
        if (file == 0) begin
            $display("ERROR: Cannot open verilog_results.csv");
            $finish;
        end
        $fwrite(file, "image_index,actual_digit,pytorch_prediction,fpga_prediction\n");
        for (i = 0; i < N; i = i + 1) begin
            @(negedge CLOCK_50);
            KEY[0] = 0;
            SW = i;
            repeat (5) @(negedge CLOCK_50);
            KEY[0] = 1;
            cycles = 0;
            while (dut.fc_finished !== 1'b1 && cycles < TIMEOUT_CYCLES) begin
                @(negedge CLOCK_50);
                cycles = cycles + 1;
            end
            observed = -1;
            if (dut.fc_finished !== 1'b1) begin
                timeouts = timeouts + 1;
                errors = errors + 1;
                $display("TIMEOUT image %0d", i);
            end else if ((^dut.prediction === 1'bx) || dut.prediction > 9) begin
                errors = errors + 1;
                $display("INVALID prediction image %0d: %b", i, dut.prediction);
            end else begin
                observed = dut.prediction;
                if (dut.prediction == expected[i][7:4]) correct = correct + 1;
                if (dut.prediction !== expected[i][3:0]) begin
                    errors = errors + 1;
                    $display("MISMATCH image %0d: PyTorch=%0d RTL=%0d actual=%0d", i, expected[i][3:0], dut.prediction, expected[i][7:4]);
                end
            end
            $fwrite(file, "%0d,%0d,%0d,%0d\n", i, expected[i][7:4], expected[i][3:0], observed);
            if ((i+1)%30 == 0) $display("Progress: %0d/%0d, errors=%0d", i+1, N, errors);
        end
        $fclose(file);
        $display("----------------------------------------");
        $display("Images tested:       %0d", N);
        $display("PyTorch correct:     %0d/%0d", pytorch_correct, N);
        $display("RTL correct:         %0d/%0d", correct, N);
        $display("PyTorch accuracy:    %0.2f%%", 100.0*pytorch_correct/N);
        $display("RTL accuracy:        %0.2f%%", 100.0*correct/N);
        $display("Prediction agreement:%0.2f%%", 100.0*(N-errors)/N);
        $display("Error count:         %0d", errors);
        $display("Timeouts:            %0d", timeouts);
        if (errors == 0) $display("PASS: All RTL predictions match PyTorch");
        else $display("FAIL: %0d predictions did not match PyTorch or were invalid", errors);
        $stop;
    end
endmodule
