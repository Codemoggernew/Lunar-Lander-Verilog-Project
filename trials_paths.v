// Pack each fixed pad's horizontal coordinate and its ground row.
module trials_paths(
    input wire [2:0] level,
    output reg [16:0] home, pickup,
    output reg [4:0] pad_half_width,
    output reg [7:0] cruise_row
);
    always @* begin
        case (level)
            3'd2: begin  // Spire Shelf
                home = {9'd34, 8'd204};
                pickup = {9'd258, 8'd124};
                pad_half_width = 15;
                cruise_row = 28;
            end
            3'd3: begin  // Needle Pass
                home = {9'd36, 8'd190};
                pickup = {9'd276, 8'd169};
                pad_half_width = 10;
                cruise_row = 23;
            end
            3'd4: begin  // Glass Docks
                home = {9'd35, 8'd188};
                pickup = {9'd280, 8'd149};
                pad_half_width = 11;
                cruise_row = 48;
            end
            3'd5: begin  // Solar Dunes
                home = {9'd35, 8'd167};
                pickup = {9'd282, 8'd211};
                pad_half_width = 10;
                cruise_row = 52;
            end
            default: begin  // Crater Rescue
                home = {9'd36, 8'd158};
                pickup = {9'd188, 8'd214};
                pad_half_width = 8;
                cruise_row = 110;
            end
        endcase
    end
endmodule
