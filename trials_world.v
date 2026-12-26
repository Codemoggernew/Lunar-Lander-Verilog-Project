module trials_world(
    input wire clk, restart, tick,
    input wire [2:0] level,
    input wire [4:2] settings,
    input wire [2:0] manual,
    output wire [16:0] home, pickup, fuel,
    output wire signed [25:0] x, y,
    output wire [1:0] result,
    output wire loaded, thrust, auto_active, frame_ready, landing_speed_ok,
    output wire [1:0] auto_target, side_jet,
    output wire [4:0] pad_half_width,
    output wire [5:0] pickup_progress
);
    wire crater_home_safe, crater_alt_safe;
    wire primary_safe = !settings[2] && (level != 3'd1 || crater_home_safe);
    wire alternate_safe = !settings[3] && (level != 3'd1 || crater_alt_safe);
    assign auto_active = settings[4] && loaded && result == 2'd0;

    wire [7:0] cruise_row;
    trials_paths pads(
        .level(level), .home(home), .pickup(pickup),
        .pad_half_width(pad_half_width), .cruise_row(cruise_row)
    );
    crater_scan scanner(
        .clk(clk), .reset(restart), .block_home(settings[2]), .block_alt(settings[3]),
        .latched_home_safe(crater_home_safe), .latched_alt_safe(crater_alt_safe)
    );

    reg [31:0] tick_delay;
    always @(posedge clk) begin
        if (restart) tick_delay <= 0;
        else tick_delay <= {tick_delay[30:0], tick};
    end

    wire flight_tick = tick_delay[31];
    wire signed [25:0] vx, vy;
    wire [2:0] controls;
    trials_pilot pilot(
        .clk(clk), .restart(restart), .tick(flight_tick), .enabled(auto_active),
        .pad_half_width(pad_half_width), .cruise_row(cruise_row),
        .primary_safe(primary_safe), .alternate_safe(alternate_safe), .manual(manual),
        .x(x), .y(y), .vx(vx), .vy(vy), .home(home), .pickup(pickup),
        .controls(controls), .auto_target(auto_target)
    );
    trials_flight flight(
        .clk(clk), .restart(restart), .tick(flight_tick), .level(level), .pad_half_width(pad_half_width),
        .primary_safe(primary_safe), .alternate_safe(alternate_safe),
        .up(controls[0]), .left_key(controls[1]), .right_key(controls[2]),
        .home(home), .pickup(pickup), .x(x), .y(y), .vx(vx), .vy(vy),
        .fuel(fuel), .loaded(loaded), .thrust(thrust), .frame_ready(frame_ready),
        .result(result), .side_jet(side_jet),
        .landing_speed_ok(landing_speed_ok), .pickup_progress(pickup_progress)
    );
endmodule
