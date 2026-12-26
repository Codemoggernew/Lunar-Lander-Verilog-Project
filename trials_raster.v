// Expands a run-length encoded map into one background pixel per valid cycle.
module trials_raster(
    input wire clk, restart, start,
    input wire [2:0] level,
    output reg [8:0] x,
    output reg [7:0] y,
    output wire [8:0] color,
    output wire valid
);
    localparam IDLE=0, FETCH=1, LOAD=2, DRAW=3;
    localparam SPIRE_START = 40735;
    localparam NEEDLE_START = 49978;
    localparam GLASS_START = 53571, DUNES_START = 60657;
    localparam MAP_WORDS = 64705;
    reg [1:0] state;
    reg [15:0] address;
    reg [15:0] maps [0:MAP_WORDS-1], word_q, run;
    initial $readmemh("assets/maps.hex", maps);
    always @(posedge clk) word_q <= maps[address];
    assign valid = state == DRAW;
    assign color = run[8:0];

    always @(posedge clk) begin
        if (restart) begin
            state <= IDLE;
            x <= 0;
            y <= 0;
            address <= 0;
        end else case (state)
            IDLE: if (start) begin
                case (level)
                    3'd2: address <= SPIRE_START;
                    3'd3: address <= NEEDLE_START;
                    3'd4: address <= GLASS_START;
                    3'd5: address <= DUNES_START;
                    default: address <= 0;
                endcase
                x <= 0;
                y <= 0;
                state <= FETCH;
            end
            FETCH: state <= LOAD;
            LOAD: begin
                run <= word_q;
                address <= address == MAP_WORDS - 1 ? 16'd0 : address + 1'b1;
                state <= DRAW;
            end
            DRAW: begin
                if (x == 319) begin
                    x <= 0;
                    y <= y + 1'b1;
                end else x <= x + 1'b1;
                if (x == 319 && y == 239) state <= IDLE;
                else if (run[15:9] == 0) state <= FETCH;
                else run[15:9] <= run[15:9] - 1'b1;
            end
        endcase
    end
endmodule
