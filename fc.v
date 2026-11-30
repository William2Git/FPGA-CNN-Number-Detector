module fc(CLOCK_50, reset_n, enable, flattened, prediction, finished, weights_ready, scores_out);
    input CLOCK_50;
    input reset_n;
    input enable;
    input [575:0] flattened;
    output reg [3:0] prediction;
    output reg finished;
    output reg weights_ready;
    output wire [399:0] scores_out;

    localparam LOAD = 0,
               IDLE = 1,
               CALC = 2,
               COMPARE = 3,
               DONE = 4;

    reg [2:0] state;
    reg [1:0] wait_counter;
    localparam WAIT_CYCLES = 3;
//1. Extract weights and rom

    reg [8:0] load_counter;
    wire [8:0] weight_addr;
    wire signed [15:0] weights_data;

    reg signed [15:0] weights [0:359]; // so each weights[] will be a 16 bit number
    reg signed [15:0] biases [0:9];

    assign weight_addr = (load_counter < 370) ? (40 + load_counter) : 409; //don't want 410 when load = 370 oor

    weights_rom u_weights_rom (
        .address(weight_addr),
        .clock(CLOCK_50),
        .q(weights_data)
    );

//2. Perform 36 multiplications

    reg [575:0] features; //36*16 bits
    reg [3:0] digit; //0-9

    wire [8:0] weight_base;
    wire [1151:0] products; //36*36

    assign weight_base = digit * 36; //weight's index, so not dealing with 16 bits thing, 36 weights per digit
    genvar i;
    generate
        for (i = 0; i < 36; i = i + 1)
        begin: multipliers
            multiplier mul (
                .A(features[i*16 +: 16]),
                .B(weights[weight_base+i]), //0-36 weights for first digit, 37-72 ... each set of weights
                .product(products[i*32 +: 32]), //save each output in a 32 bit space in the products
                .result()
            );
        end
    endgenerate

//3. 4 parallel adder trees

    wire signed [15:0] selected_bias;
    wire signed [31:0] extended_bias;
    wire signed [31:0] tree_bias;

    wire signed [35:0] partial_sum [0:3];

    assign selected_bias = biases[digit];
    assign extended_bias = selected_bias; //signed so auto extended
    assign tree_bias = extended_bias <<< 8; //multiplied by 256 since all the multiplication's 32 bits are multiplied by another 256

    genvar j;

    generate
        for (j = 0; j < 4; j = j + 1)
        begin: trees
            accumrelu tree(
                .products(products[j*288 +: 288]), //add the 9 32 bits product
                .bias((j == 0) ? tree_bias : 32'sd0), //bias 0 or nonzero only when j==0 so only added once
                .out(partial_sum[j]), //out to partial sum
                .result()
            );
        end
    endgenerate

//4. combine partial sums

    wire signed [39:0] sum01;
    wire signed [39:0] sum23;
    wire signed [39:0] final_sum;

    assign sum01 = partial_sum[0] + partial_sum[1];
    assign sum23 = partial_sum[2] + partial_sum[3];

    assign final_sum = sum01 + sum23;

//5. score register and comparing max

    reg signed [39:0] scores [0:9];

    reg signed [39:0] best_score;
    reg [3:0] best_digit;

    integer k;

    always @(*) 
    begin
        best_score = scores[0];
        best_digit = 0;
        for (k = 1; k < 10; k = k + 1)
        begin
            if (scores[k] > best_score)
            begin
                best_score = scores[k];
                best_digit = k;
            end
        end
    end

    // Connect all 10 score registers to output.

    genvar s;

    generate
        for (s = 0; s < 10; s = s + 1)
        begin: scored
            assign scores_out[s*40 +: 40] = scores[s];
        end
    endgenerate

//6.FSM

    integer r;

    always @(posedge CLOCK_50)
    begin
        if (!reset_n)
        begin
            wait_counter <= 0;
            state <= LOAD;
            load_counter <= 0;
            weights_ready <= 0;
            finished <= 0;
            prediction <= 0;
            digit <= 0;
            features <= 0;
            for (r = 0; r < 10; r = r + 1)
                scores[r] <= 0;
        end
        else 
        begin
            case (state)
                LOAD: 
                begin
                    if (load_counter == 0)
                        load_counter <= 1;
                    else 
                    begin
                        // ROM has one-cycle read latency.
                        if (load_counter <= 360)
                            weights[load_counter-1] <= weights_data;
                        else
                            biases[load_counter-361] <= weights_data;
                        if (load_counter == 370)
                        begin
                            weights_ready <= 1;
                            state <= IDLE;
                        end
                        else
                            load_counter <= load_counter + 1;
                    end
                end
                IDLE: 
                begin
                    if (enable)
                    begin
                        wait_counter <= 0;
                        features <= flattened;
                        digit <= 0;
                        finished <= 0;
                        state <= CALC;
                    end
                end

                CALC:
                begin
                    if (wait_counter == WAIT_CYCLES - 1)
                    begin
                        // Save complete score for current digit.
                        //realized computation not done in 1 cycle so set wait_counter of 3 clockcycles
                        scores[digit] <= final_sum;
                        wait_counter <= 0;
                        if (digit == 9)
                            state <= COMPARE;
                        else
                            digit <= digit + 1;
                    end
                    else
                    begin
                        wait_counter <= wait_counter + 1;
                    end
                end

                COMPARE:
                begin
                    if (wait_counter == WAIT_CYCLES - 1)
                        begin
                        prediction <= best_digit;
                        finished <= 1;
                        state <= DONE;
                        end
                    else
                        begin
                            wait_counter <= wait_counter + 1;
                        end
                end

                DONE:
                begin
                    if (!enable)
                        state <= IDLE;
                end

                default: 
                begin
                    state <= LOAD;
                    load_counter <= 0;
                    weights_ready <= 0;
                    finished <= 0;
                end
            endcase
        end
    end
endmodule