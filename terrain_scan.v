// Builds a height profile from the first solid pixel in each column, then checks the two landing footprints.
module terrain_scan #(
    parameter [7:0] HOME_X = 8'd14,
    parameter [7:0] ALT_X = 8'd90
) (
    input wire clk,
    input wire reset,
    input wire pixel_valid,
    input wire [7:0] x,
    input wire [6:0] y,
    input wire solid,
    input wire [7:0] profile_x,
    output reg [6:0] profile_y,
    output wire surface_hit,
    output reg scan_valid,
    output wire home_safe,
    output wire alt_safe,
    output wire [6:0] home_ground_y,
    output wire [6:0] alt_ground_y
);
    reg [159:0] seen;
    reg [6:0] surface_profile [0:159];
    reg scanning;
    wire first_pixel = pixel_valid && (x == 0) && (y == 0);
    wire accepted = !reset && pixel_valid && (scanning || first_pixel);
    wire last_pixel = accepted && (x == 159) && (y == 119);
    assign surface_hit = accepted && solid && ((y == 0) || !seen[x]);

    always @(posedge clk) begin
        profile_y <= surface_profile[profile_x];
        if (surface_hit)
            surface_profile[x] <= y;
        else if (accepted && y == 119 && !seen[x])
            surface_profile[x] <= 7'd127;
    end

    always @(posedge clk) begin
        if (reset) begin
            scanning <= 1'b0;
            scan_valid <= 1'b0;
        end else begin
            scan_valid <= last_pixel;
            if (first_pixel)
                scanning <= 1'b1;
            else if (last_pixel)
                scanning <= 1'b0;
            if (accepted && (y == 0 || surface_hit))
                seen[x] <= solid;
        end
    end

    landing_check #(.PAD_X(HOME_X)) home (
        .clk(clk), .reset(reset), .frame_start(first_pixel), .frame_end(last_pixel),
        .surface_hit(surface_hit), .x(x), .y(y), .safe(home_safe), .ground_y(home_ground_y)
    );
    landing_check #(.PAD_X(ALT_X)) alternate (
        .clk(clk), .reset(reset), .frame_start(first_pixel), .frame_end(last_pixel),
        .surface_hit(surface_hit), .x(x), .y(y), .safe(alt_safe), .ground_y(alt_ground_y)
    );
endmodule
