module trials_top(
    input wire CLOCK_50, PS2_CLK, PS2_DAT,
    input wire [4:2] SW,
    output wire [7:0] VGA_R, VGA_G, VGA_B,
    output wire VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK,
    output wire [6:0] HEX0,
    output wire [4:0] LEDR
);
    wire clk = CLOCK_50;
    reg [3:0] power = 0;
    wire boot = !power[3];
    always @(posedge clk) if (boot) power <= power + 1'b1;

    wire [2:0] manual;
    wire choose, retry;
    wire [2:0] choice;
    trials_keys keyboard(
        .clk(clk), .reset(boot), .ps_clk(PS2_CLK), .ps_data(PS2_DAT), .held(manual),
        .choose(choose), .choice(choice), .retry(retry)
    );
    reg [2:0] level;
    reg restart;
    always @(posedge clk) begin
        if (boot) begin
            level <= 3'd1;
            restart <= 1;
        end else begin
            if (choose) level <= choice;
            restart <= choose || retry;
        end
    end

    reg [4:2] switch_meta, settings;
    reg [19:0] counter;
    wire tick = counter == 833332;
    always @(posedge clk) begin
        switch_meta <= SW;
        settings <= switch_meta;
        if (restart || tick) counter <= 0;
        else counter <= counter + 1'b1;
    end

    wire [16:0] home, pickup, fuel;
    wire signed [25:0] x, y;
    wire [1:0] result, auto_target, side_jet;
    wire [4:0] pad_half_width;
    wire [5:0] pickup_progress;
    wire loaded, thrust, auto_active, frame_ready, landing_speed_ok;
    trials_world world(
        .clk(clk), .restart(restart), .tick(tick), .level(level), .settings(settings), .manual(manual),
        .home(home), .pickup(pickup), .fuel(fuel), .x(x), .y(y), .result(result), .loaded(loaded),
        .thrust(thrust), .auto_active(auto_active), .frame_ready(frame_ready),
        .landing_speed_ok(landing_speed_ok), .auto_target(auto_target), .pickup_progress(pickup_progress),
        .pad_half_width(pad_half_width), .side_jet(side_jet)
    );

    wire [8:0] scan_x, background, plot_x, color;
    wire [7:0] scan_y, plot_y;
    wire scan_valid, write;
    trials_raster raster(
        .clk(clk), .restart(restart), .start(frame_ready), .level(level),
        .x(scan_x), .y(scan_y), .color(background), .valid(scan_valid)
    );
    trials_overlay display(
        .clk(clk), .restart(restart), .loaded(loaded), .thrust(thrust),
        .pad_half_width(pad_half_width), .side_jet(side_jet),
        .auto_active(auto_active), .landing_speed_ok(landing_speed_ok), .result(result),
        .auto_target(auto_target), .pickup_progress(pickup_progress),
        .settings(settings), .home(home), .pickup(pickup), .ship_x(x), .ship_y(y),
        .scan_x(scan_x), .scan_y(scan_y), .background(background), .scan_valid(scan_valid),
        .plot_x(plot_x), .plot_y(plot_y), .color(color), .write(write)
    );
    vga_adapter #(
        .RESOLUTION("320x240"), .COLOR_DEPTH(9), .BACKGROUND_IMAGE("assets/black.mif")
    ) monitor(
        .resetn(!boot), .clock(clk), .color(color), .x(plot_x), .y(plot_y), .write(write),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B), .VGA_HS(VGA_HS), .VGA_VS(VGA_VS),
        .VGA_BLANK_N(VGA_BLANK_N), .VGA_SYNC_N(VGA_SYNC_N), .VGA_CLK(VGA_CLK)
    );

    // 0 is empty. The remaining fuel is shown in nine coarse bands.
    reg [3:0] fuel_band;
    always @(posedge clk) begin
        if (fuel > 53333) fuel_band <= 9;
        else if (fuel > 46666) fuel_band <= 8;
        else if (fuel > 40000) fuel_band <= 7;
        else if (fuel > 33333) fuel_band <= 6;
        else if (fuel > 26666) fuel_band <= 5;
        else if (fuel > 20000) fuel_band <= 4;
        else if (fuel > 13333) fuel_band <= 3;
        else if (fuel > 6666) fuel_band <= 2;
        else if (fuel != 0) fuel_band <= 1;
        else fuel_band <= 0;
    end
    part1_hex_decoder fuel_display(.value(fuel_band), .segments(HEX0));
    assign LEDR[0] = auto_active;
    assign LEDR[1] = result == 2'd2;
    assign LEDR[2] = result == 2'd1 || result == 2'd3;
    assign LEDR[3] = settings[2];
    assign LEDR[4] = settings[3];
endmodule
