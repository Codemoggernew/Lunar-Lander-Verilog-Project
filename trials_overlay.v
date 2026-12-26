// Draw the level, sprites and small status HUD. HEX0 carries fuel.
module trials_overlay(
    input wire clk, restart, loaded, thrust, auto_active, landing_speed_ok,
    input wire [4:0] pad_half_width,
    input wire [1:0] result, auto_target, side_jet,
    input wire [5:0] pickup_progress,
    input wire [4:2] settings,
    input wire [16:0] home, pickup,
    input wire signed [25:0] ship_x, ship_y,
    input wire [8:0] scan_x, background,
    input wire [7:0] scan_y,
    input wire scan_valid,
    output reg [8:0] plot_x, color,
    output reg [7:0] plot_y,
    output reg write
);
    localparam GOLD=9'o752, CYAN=9'o267, GREY=9'o334, KEY_COLOR=9'h1c7;
    localparam GREEN=9'o373, AMBER=9'o742, RED=9'o722, WHITE=9'o777, DARK=9'o012;
    localparam PLAY=0, CRASH=1, WIN=2, STRANDED=3;
    localparam HOLD=0, PRIMARY=1, ALTERNATE=2;
    wire signed [10:0] px = $signed({2'b0, scan_x}), py = $signed({3'b0, scan_y});
    wire signed [10:0] sx = ship_x >>> 16, sy = ship_y >>> 16;
    wire signed [10:0] rover_x = $signed({2'b0, pickup[16:8]});
    wire signed [10:0] rover_y = $signed({3'b0, pickup[7:0]});
    wire signed [10:0] ship_u = px - sx + 12, ship_v = py - sy + 13;
    wire signed [10:0] rover_u = px - rover_x + 12, rover_v = py - rover_y + 20;
    wire ship_hit = ship_u >= 0 && ship_u < 24 && ship_v >= 0 && ship_v < 28;
    wire rover_hit = !loaded && rover_u >= 0 && rover_u < 24 && rover_v >= 0 && rover_v < 28;

    function pad_pixel(
        input [16:0] pad, input signed [10:0] x, y,
        input signed [10:0] half_width
    );
        reg signed [10:0] cx, cy;
        begin
            cx = $signed({2'b0, pad[16:8]});
            cy = $signed({3'b0, pad[7:0]});
            pad_pixel = x >= cx - half_width && x < cx + half_width && y >= cy && y < cy + 3;
        end
    endfunction

    function rock_pixel(input [16:0] pad, input signed [10:0] x, y);
        reg signed [10:0] cx, cy;
        begin
            cx = $signed({2'b0, pad[16:8]});
            cy = $signed({3'b0, pad[7:0]});
            rock_pixel = x >= cx - 2 && x < cx + 2 && y >= cy - 8 && y < cy;
        end
    endfunction

    reg [8:0] scenery;
    wire signed [10:0] half_width = $signed({6'd0, pad_half_width});
    wire primary_pixel = pad_pixel(home, px, py, half_width);
    wire alternate_pixel = pad_pixel(pickup, px, py, half_width);
    always @* begin
        scenery = background;
        if (primary_pixel) scenery = auto_target == PRIMARY ? GREEN : GOLD;
        if (alternate_pixel) scenery = auto_target == ALTERNATE ? GREEN : CYAN;
        if (loaded && ((settings[2] && rock_pixel(home, px, py)) ||
                       (settings[3] && rock_pixel(pickup, px, py)))) scenery = GREY;
        if (result == PLAY && py >= sy - 1 && py <= sy &&
            ((side_jet == 2'd1 && px > sx + 6 && px < sx + 10) ||
             (side_jet == 2'd2 && px < sx - 6 && px > sx - 10))) scenery = AMBER;
    end

    // Labels use five rows of pixels. Display each glyph pixel at twice its size.
    localparam AUTO_ROWS=0, WIN_ROWS=5, CRASH_ROWS=10, EMPTY_ROWS=15;
    localparam SPEED_ROWS=20, HOLD_ROWS=25, ROVER_ROWS=30;
    reg [55:0] hud_font [0:34];
    initial $readmemh("assets/hud.hex", hud_font);

    wire hud_row = scan_y >= 6 && scan_y < 16;
    wire playing = result == PLAY;
    wire holding = auto_active && auto_target == HOLD;
    wire status_region = hud_row && (auto_active || !playing) && scan_x >= 8 && scan_x < 48;
    wire speed_region = hud_row && playing && scan_x >= 64 && scan_x < 104;
    wire speed_dot = hud_row && playing && scan_x >= 110 && scan_x < 118;
    wire rover_region = hud_row && loaded && playing && scan_x >= 128 && scan_x < 240;

    wire pickup_bar = playing && !loaded && pickup_progress != 0 &&
        scan_y >= 9 && scan_y < 13 && scan_x >= 128 && scan_x < 188;
    wire [8:0] pickup_dx = scan_x - 9'd128;
    wire pickup_filled = pickup_dx < {3'd0, pickup_progress};

    reg [8:0] label_start, label_ink;
    reg [5:0] label_base;
    always @* begin
        label_start = 9'd8;
        label_base = AUTO_ROWS;
        label_ink = GREEN;
        if (rover_region) begin
            label_start = 9'd128;
            label_base = ROVER_ROWS;
        end else if (speed_region) begin
            label_start = 9'd64;
            label_base = SPEED_ROWS;
            label_ink = WHITE;
        end else begin
            case (result)
                WIN: label_base = WIN_ROWS;
                CRASH: begin label_base = CRASH_ROWS; label_ink = RED; end
                STRANDED: begin label_base = EMPTY_ROWS; label_ink = AMBER; end
                default: if (holding) begin label_base = HOLD_ROWS; label_ink = AMBER; end
            endcase
        end
    end

    wire text_region = status_region || speed_region || rover_region;
    wire [8:0] text_dx = scan_x - label_start;
    wire [7:0] text_dy = scan_y - 8'd6;
    wire [5:0] glyph_address = label_base + (hud_row ? {3'b0, text_dy[3:1]} : 6'd0);
    wire [55:0] glyph_row = hud_font[glyph_address];
    wire letter_on = text_region && glyph_row[6'd55 - text_dx[6:1]];
    wire hud_on = text_region || speed_dot || pickup_bar;
    wire [8:0] hud_pixel = speed_dot ? (landing_speed_ok ? GREEN : AMBER) :
        (pickup_bar ? (pickup_filled ? GREEN : GREY) : (letter_on ? label_ink : DARK));

    reg [11:0] ship_rom [0:5375], rover_rom [0:671];
    initial $readmemh("assets/ship.hex", ship_rom);
    initial $readmemh("assets/rover.hex", rover_rom);
    wire [2:0] sprite_frame = {loaded, thrust, 1'b0};
    reg [12:0] ship_addr;
    reg [9:0] rover_addr;
    reg [11:0] ship_color, rover_color;
    reg ship_selected, ship_q, rover_selected, rover_q;
    reg [8:0] x1, x2, scene1, scene2;
    reg [7:0] y1, y2;
    reg valid1, valid2, hud1, hud2;
    reg [8:0] hud_color1, hud_color2;

    always @(posedge clk) begin
        ship_addr <= ship_hit ? sprite_frame * 672 + ship_v[4:0] * 24 + ship_u[4:0] : 0;
        rover_addr <= rover_hit ? rover_v[4:0] * 24 + rover_u[4:0] : 0;
        ship_color <= ship_rom[ship_addr];
        rover_color <= rover_rom[rover_addr];
        ship_selected <= ship_hit;
        rover_selected <= rover_hit;
        ship_q <= ship_selected;
        rover_q <= rover_selected;

        x1 <= scan_x;
        x2 <= x1;
        plot_x <= x2;
        y1 <= scan_y;
        y2 <= y1;
        plot_y <= y2;
        scene1 <= scenery;
        scene2 <= scene1;
        valid1 <= scan_valid && !restart;
        valid2 <= valid1 && !restart;
        write <= valid2 && !restart;
        hud1 <= hud_on;
        hud2 <= hud1;
        hud_color1 <= hud_pixel;
        hud_color2 <= hud_color1;

        if (hud2) color <= hud_color2;
        else if (ship_q && ship_color[8:0] != KEY_COLOR) color <= ship_color[8:0];
        else if (rover_q && rover_color[8:0] != KEY_COLOR) color <= rover_color[8:0];
        else color <= scene2;
    end
endmodule
