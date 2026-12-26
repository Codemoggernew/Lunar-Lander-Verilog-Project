// Feeds a 160 by 120 solid/empty collision image to the terrain scanner. The rocks alter this collision image.
// Scan the collision image in raster order. Two switch-controlled rocks rise
// four scan rows above their pads, enough for landing_check to reject them.
module crater_scan(input clk, reset, block_home, block_alt,
    output reg latched_home_safe, latched_alt_safe);
    reg [7:0] col;
    reg [6:0] row;
    reg [6:0] heights [0:159];
    initial $readmemh("assets/crater_height.hex", heights);
    reg [7:0] x;
    reg [6:0] y, height;
    reg valid;
    always @(posedge clk) begin
        if (reset) begin col<=0; row<=0; valid<=0; end
        else begin
            if (col==159) begin col<=0; row<=row==119 ? 0 : row+1'b1; end
            else col<=col+1'b1;
            x<=col; y<=row; height<=heights[col]; valid<=1;
        end
    end
    wire rock=(block_home && (x==17 || x==18)) ||
              (block_alt && (x==93 || x==94));
    // A pixel is solid at or below the surface. In the rock columns, solidity starts four rows sooner.
    wire solid=y>=height || (rock && y+7'd4>=height);
    wire verdict,home_safe,alt_safe;
    wire [6:0] home_y,alt_y;
    terrain_scan scan(.clk(clk),.reset(reset),.pixel_valid(valid),.x(x),.y(y),
        .solid(solid),.profile_x(8'd0),.home_safe(home_safe),.alt_safe(alt_safe),
        .home_ground_y(home_y),.alt_ground_y(alt_y),.scan_valid(verdict));
    // Save the complete scan verdict so guidance has stable pad-safety bits between frames.
    always @(posedge clk) begin
        if (reset) begin
            latched_home_safe<=0;
            latched_alt_safe<=0;
        end else if (verdict) begin
            latched_home_safe<=home_safe;
            latched_alt_safe<=alt_safe;
        end
    end
endmodule
