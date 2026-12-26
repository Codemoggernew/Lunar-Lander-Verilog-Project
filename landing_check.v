// Checks all eight columns under one landing pad. A missing column or more than two rows of height spread rejects the pad.
module landing_check #(
    parameter [7:0] PAD_X = 8'd14
) (
    input wire clk,
    input wire reset,
    input wire frame_start,
    input wire frame_end,
    input wire surface_hit,
    input wire [7:0] x,
    input wire [6:0] y,
    output reg safe,
    output reg [6:0] ground_y
);
    reg [6:0] min_y, max_y;
    reg [3:0] count;

    wire [6:0] old_min = frame_start ? 7'd127 : min_y;
    wire [6:0] old_max = frame_start ? 7'd0 : max_y;
    wire [3:0] old_count = frame_start ? 4'd0 : count;
    wire on_pad = surface_hit && (x >= PAD_X) && (x < PAD_X + 8);
    wire [6:0] next_min = on_pad && y < old_min ? y : old_min;
    wire [6:0] next_max = on_pad && y > old_max ? y : old_max;
    wire [3:0] next_count = old_count + on_pad;

    always @(posedge clk) begin
        if (reset) begin
            min_y <= 7'd127;
            max_y <= 7'd0;
            count <= 4'd0;
            safe <= 1'b0;
            ground_y <= 7'd127;
        end else begin
            min_y <= next_min;
            max_y <= next_max;
            count <= next_count;
            if (frame_end) begin
                safe <= (next_count == 8) && (next_max - next_min <= 2);
                ground_y <= next_count == 8 ? next_min : 7'd127;
            end
        end
    end
endmodule
