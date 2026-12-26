// Fixed-point motion, terrain collision and docking for the fixed-pad missions.
module trials_flight(
    input wire clk, restart, tick, primary_safe, alternate_safe,
    input wire [2:0] level,
    input wire [4:0] pad_half_width,
    input wire up, left_key, right_key,
    input wire [16:0] home, pickup,
    output reg signed [25:0] x, y, vx, vy,
    output reg [16:0] fuel,
    output reg loaded, thrust, frame_ready,
    output reg [1:0] result, side_jet,
    output wire landing_speed_ok,
    output wire [5:0] pickup_progress
);
    localparam PLAY=0, CRASH=1, WIN=2, STRANDED=3;
    localparam AIR=0, BASE=1, DOCK=2, ROCK=3;
    localparam IDLE=0, FORCE=1, MOVE=2, ISSUE=3, SAMPLE=4, DECK_TEST=5,
               CONTACT=6, GROUND_TEST=7, REST=8, FINISH=9;

    reg [3:0] phase;
    reg [1:0] surface, contact_id;
    reg test_pickup, main_on, side_on, steer_right;
    reg [5:0] dock_ticks;
    assign pickup_progress = surface == DOCK && !loaded ? dock_ticks : 6'd0;
    reg [6:0] dry_ticks;
    reg signed [25:0] contact_top;
    reg signed [10:0] ground_l, ground_r;

    function signed [25:0] fp(input signed [10:0] position);
        fp = $signed(position) <<< 16;
    endfunction

    function signed [25:0] magnitude(input signed [25:0] value);
        magnitude = value < 0 ? -value : value;
    endfunction

    function at_rock(input [16:0] pad, input signed [25:0] ship_x, ship_y);
        at_rock = magnitude(ship_x - fp($signed({2'b0, pad[16:8]}))) < fp(9) &&
            ship_y + fp(7) >= fp($signed({3'b0, pad[7:0]})) - fp(8) &&
            ship_y + fp(7) <= fp($signed({3'b0, pad[7:0]})) + fp(4);
    endfunction

    function deck_side(
        input [16:0] pad, input signed [10:0] px, py, half_width
    );
        reg signed [10:0] cx, cy;
        begin
            cx = $signed({2'b0, pad[16:8]});
            cy = $signed({3'b0, pad[7:0]});
            deck_side = px >= cx - half_width && px < cx + half_width && py >= cy && py < cy + 4;
        end
    endfunction

    wire rock_hit = loaded && vy >= 0 &&
        ((!primary_safe && at_rock(home, x, y)) || (!alternate_safe && at_rock(pickup, x, y)));
    wire signed [25:0] main_acc = loaded ? 26'sd402 : 26'sd473;
    wire signed [25:0] side_acc = loaded ? 26'sd186 : 26'sd218;
    wire [6:0] burn = (main_on ? 7'd20 : 7'd0) + (side_on ? 7'd8 : 7'd0);

    // Use the same drift and descent limits for the HUD and touchdown.
    assign landing_speed_ok = vx >= -26'sd8738 && vx <= 26'sd8738 && vy <= 26'sd16384;

    // The first two samples are the feet. The remaining samples detect hull collisions.
    reg [3:0] probe;
    reg signed [4:0] dx, dy;
    always @* begin
        case (probe)
            0: begin dx = -7; dy = 7; end
            1: begin dx = 6; dy = 7; end
            2: begin dx = -5; dy = 4; end
            3: begin dx = 5; dy = 4; end
            4: begin dx = -5; dy = 3; end
            5: begin dx = 5; dy = 3; end
            6: begin dx = -3; dy = -8; end
            7: begin dx = 0; dy = -8; end
            8: begin dx = 3; dy = -8; end
            9: begin dx = -5; dy = -3; end
            10: begin dx = 5; dy = -3; end
            11: begin dx = -5; dy = 0; end
            12: begin dx = 5; dy = 0; end
            13: begin dx = -2; dy = 3; end
            14: begin dx = 2; dy = 3; end
            default: begin dx = 0; dy = 3; end
        endcase
    end

    wire signed [10:0] sx = x >>> 16, sy = y >>> 16;
    wire signed [10:0] sample_x = sx + dx, sample_y = sy + dy;
    wire [8:0] column = sample_x < 0 ? 9'd0 : (sample_x > 319 ? 9'd319 : sample_x[8:0]);
    reg [10:0] terrain_start;
    always @* begin
        case (level)
            3'd2: terrain_start = 11'd320;
            3'd3: terrain_start = 11'd640;
            3'd4: terrain_start = 11'd960;
            3'd5: terrain_start = 11'd1280;
            default: terrain_start = 0;
        endcase
    end
    wire [10:0] address = {2'b0, column} + terrain_start;
    reg [23:0] columns [0:1599], terrain;
    initial $readmemh("assets/terrain.hex", columns);
    always @(posedge clk) terrain <= columns[address];
    wire signed [10:0] ground = $signed({3'b0, terrain[23:16]});
    wire signed [10:0] roof = $signed({3'b0, terrain[15:8]});
    wire signed [10:0] underside = $signed({3'b0, terrain[7:0]});
    wire signed [10:0] half_width = $signed({6'd0, pad_half_width});
    wire solid = (sample_y >= roof && sample_y <= underside) ||
        (probe >= 2 && (sample_y >= ground || deck_side(home, sample_x, sample_y, half_width) ||
            deck_side(pickup, sample_x, sample_y, half_width)));

    wire [16:0] candidate = test_pickup ? pickup : home;
    wire signed [10:0] center = $signed({2'b0, candidate[16:8]});
    wire signed [10:0] pad_height = $signed({3'b0, candidate[7:0]});
    wire left_fits = sx - 7 >= center - half_width && sx - 7 < center + half_width;
    wire right_fits = sx + 6 >= center - half_width && sx + 6 < center + half_width;
    wire signed [10:0] feet = sy + 11'sd7;
    wire signed [10:0] lip = (left_fits ? ground_r : ground_l) - pad_height;
    wire signed [10:0] highest = ground_l < ground_r ? ground_l : ground_r;
    wire signed [10:0] step_height = ground_l - ground_r;
    wire deck_touch = (left_fits || right_fits) && vy >= 0 &&
        y + fp(7) >= fp(pad_height) && y + fp(7) <= fp(pad_height) + fp(4);

    task crash;
        begin
            result <= CRASH;
            thrust <= 0;
            side_jet <= 0;
            phase <= FINISH;
        end
    endtask

    always @(posedge clk) begin
        frame_ready <= 0;
        if (restart) begin
            phase <= IDLE;
            surface <= BASE;
            x <= fp($signed({2'b0, home[16:8]}));
            y <= fp($signed({3'b0, home[7:0]}) - 11'sd7);
            vx <= 0;
            vy <= 0;
            fuel <= 60000;
            dock_ticks <= 0;
            dry_ticks <= 0;
            loaded <= 0;
            thrust <= 0;
            result <= PLAY;
            side_jet <= 0;
        end else case (phase)
            IDLE: if (tick) begin
                if (result != PLAY) phase <= FINISH;
                else begin
                    main_on <= up && fuel != 0;
                    side_on <= (left_key ^ right_key) && fuel != 0;
                    steer_right <= right_key;
                    phase <= FORCE;
                end
            end
            FORCE: begin
                fuel <= fuel < {10'd0, burn} ? 17'd0 : fuel - {10'd0, burn};
                thrust <= main_on;
                // Exhaust goes opposite the direction of lateral thrust.
                side_jet <= side_on && (surface == AIR || main_on) ?
                    (steer_right ? 2'd2 : 2'd1) : 2'd0;
                if (surface != AIR && !main_on) phase <= REST;
                else begin
                    vx <= (surface == AIR ? vx : 26'sd0) +
                        (side_on ? (steer_right ? side_acc : -side_acc) : 26'sd0);
                    vy <= (surface == AIR ? vy : 26'sd0) + 26'sd218 -
                        (main_on ? main_acc : 26'sd0);
                    if (surface != AIR) begin
                        dock_ticks <= 0;
                        dry_ticks <= 0;
                    end
                    surface <= AIR;
                    phase <= MOVE;
                end
            end
            REST: begin
                if (!loaded && surface == DOCK) begin
                    if (dock_ticks == 59) loaded <= 1;
                    else dock_ticks <= dock_ticks + 1'b1;
                end
                if (fuel == 0) begin
                    if (dry_ticks == 71) result <= STRANDED;
                    else dry_ticks <= dry_ticks + 1'b1;
                end
                phase <= FINISH;
            end
            MOVE: begin
                x <= x + vx;
                y <= y + vy;
                probe <= 0;
                test_pickup <= 0;
                phase <= ISSUE;
            end
            ISSUE: phase <= SAMPLE;
            SAMPLE: begin
                if (probe == 0) ground_l <= ground;
                if (probe == 1) ground_r <= ground;
                if (loaded && fuel == 0) begin
                    result <= STRANDED;
                    thrust <= 0;
                    side_jet <= 0;
                    phase <= FINISH;
                end else if (rock_hit || solid) crash;
                else if (probe == 15) phase <= DECK_TEST;
                else begin
                    probe <= probe + 1'b1;
                    phase <= ISSUE;
                end
            end
            DECK_TEST: begin
                if (deck_touch) begin
                    if (left_fits && right_fits) begin
                        contact_id <= test_pickup ? DOCK : BASE;
                        contact_top <= fp(pad_height);
                        phase <= CONTACT;
                    end else if (lip >= -2 && lip <= 2) begin
                        contact_id <= ROCK;
                        contact_top <= fp(pad_height);
                        phase <= CONTACT;
                    end else crash;
                end else if (test_pickup) phase <= GROUND_TEST;
                else test_pickup <= 1;
            end
            GROUND_TEST: begin
                if (sx < -8 || sx > 328 || sy < -90 || sy > 245) crash;
                else if (feet >= highest && (vy >= 0 || feet > highest)) begin
                    if (step_height > 3 || step_height < -3 || vy < 0) crash;
                    else begin
                        contact_id <= ROCK;
                        contact_top <= fp(highest);
                        phase <= CONTACT;
                    end
                end else phase <= FINISH;
            end
            CONTACT: begin
                if (!landing_speed_ok) crash;
                else begin
                    surface <= contact_id;
                    y <= contact_top - fp(7);
                    vx <= 0;
                    vy <= 0;
                    if (loaded && ((contact_id == BASE && primary_safe) ||
                                   (contact_id == DOCK && alternate_safe))) result <= WIN;
                    dock_ticks <= 0;
                    side_jet <= 0;
                    phase <= FINISH;
                end
            end
            FINISH: begin
                frame_ready <= 1;
                phase <= IDLE;
            end
            default: phase <= IDLE;
        endcase
    end
endmodule
