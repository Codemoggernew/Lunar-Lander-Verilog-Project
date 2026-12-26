// Return assist for fixed pads. All outbound thrust comes from the keyboard.
module trials_pilot(
    input wire clk, restart, tick, enabled, primary_safe, alternate_safe,
    input wire [4:0] pad_half_width,
    input wire [7:0] cruise_row,
    input wire [2:0] manual,
    input wire signed [25:0] x, y, vx, vy,
    input wire [16:0] home, pickup,
    output wire [2:0] controls,
    output wire [1:0] auto_target
);
    localparam HOLD=0, PRIMARY=1, ALTERNATE=2;
    localparam CLIMB=0, CROSS=1, DESCEND=2;
    reg [1:0] target, next_target, leg, next_leg;
    reg signed [25:0] hold_x, next_hold_x, error_x, error_y;
    reg signed [25:0] goal_x;
    wire lateral = |manual[2:1];
    wire signed [25:0] cruise_y = fp($signed({3'b0, cruise_row}));

    function signed [25:0] fp(input signed [10:0] position);
        fp = $signed(position) <<< 16;
    endfunction

    function signed [25:0] magnitude(input signed [25:0] value);
        magnitude = value < 0 ? -value : value;
    endfunction

    always @* begin
        if (target == PRIMARY && primary_safe) next_target = PRIMARY;
        else if (target == ALTERNATE && alternate_safe) next_target = ALTERNATE;
        else if (primary_safe) next_target = PRIMARY;
        else if (alternate_safe) next_target = ALTERNATE;
        else next_target = HOLD;
    end

    wire [16:0] pad = next_target == PRIMARY ? home : pickup;
    wire signed [25:0] pad_x = fp($signed({2'b0, pad[16:8]}));
    wire signed [25:0] pad_y = fp($signed({3'b0, pad[7:0]}));
    wire signed [25:0] alignment = pad_half_width > 10 ?
        fp($signed({6'd0, pad_half_width}) - 11'sd8) : fp(2);
    wire descending = next_target != HOLD && next_leg == DESCEND;

    always @* begin
        next_leg = leg;
        next_hold_x = hold_x;
        if (next_target != target || !enabled) begin
            next_leg = CLIMB;
            next_hold_x = x;
        end

        goal_x = pad_x;
        if (next_target == HOLD) goal_x = next_hold_x;
        else if (next_leg == CLIMB) begin
            if (y <= cruise_y + fp(1)) next_leg = CROSS;
            else goal_x = next_hold_x;
        end
        if (next_leg == DESCEND && (lateral || magnitude(pad_x - x) > alignment)) begin
            next_leg = CLIMB;
            next_hold_x = x;
            goal_x = x;
        end
        if (next_leg == CROSS && magnitude(pad_x - x) < 26'sd42000 && magnitude(vx) < 26'sd4600)
            next_leg = DESCEND;

        error_x = goal_x - x;
        error_y = (next_target != HOLD && next_leg == DESCEND ? pad_y - fp(4) : cruise_y) - y;
    end

    always @(posedge clk) begin
        if (restart || !enabled) begin
            target <= HOLD;
            leg <= CLIMB;
            hold_x <= x;
        end else if (tick) begin
            target <= next_target;
            leg <= next_leg;
            hold_x <= next_hold_x;
        end
    end

    // Retain the original pipelined braking calculation. The world delays the flight tick.
    reg signed [25:0] sampled_x, sampled_y;
    reg [25:0] distance_x, distance_y;
    reg [31:0] square_x, square_y;
    reg [17:0] divide_x, divide_y;
    reg [35:0] quotient_x, quotient_y;
    wire [15:0] root_x, root_y;
    pilot_sqrt brake_x(.clk(clk), .number(square_x), .root(root_x));
    pilot_sqrt brake_y(.clk(clk), .number(square_y), .root(root_y));

    function signed [25:0] desired_speed(
        input signed [25:0] error, input [25:0] near_speed, limit_speed,
        input [15:0] brake_speed
    );
        reg [25:0] bounded;
        begin
            bounded = near_speed < limit_speed ? near_speed : limit_speed;
            if ({10'd0, brake_speed} < bounded) bounded = {10'd0, brake_speed};
            desired_speed = error < 0 ? -$signed(bounded) : $signed(bounded);
        end
    endfunction

    reg signed [25:0] bounded_vx, bounded_vy, desired_vx, desired_vy;
    reg signed [25:0] left_threshold, right_threshold, lift_threshold;
    reg auto_left, auto_right, auto_up;
    always @(posedge clk) begin
        sampled_x <= error_x;
        sampled_y <= error_y;
        distance_x <= magnitude(sampled_x);
        distance_y <= magnitude(sampled_y);
        square_x <= distance_x >= 26'd17179869 ? 32'hffffffff : distance_x * 32'd250;
        square_y <= distance_y >= 26'd19522578 ? 32'hffffffff : distance_y * 32'd220;
        divide_x <= distance_x >= 26'd1536000 ? 18'd192000 : distance_x[20:3];
        divide_y <= distance_y >= 26'd1536000 ? 18'd192000 : distance_y[20:3];
        quotient_x <= divide_x * 18'd174763;
        quotient_y <= divide_y * 18'd174763;
        bounded_vx <= desired_speed(sampled_x, {9'd0, quotient_x[35:19]}, 26'd64000, root_x);
        bounded_vy <= desired_speed(sampled_y, {9'd0, quotient_y[35:19]},
                                    descending ? 26'd9000 : 26'd49000, root_y);
        desired_vx <= bounded_vx;
        desired_vy <= bounded_vy;
        left_threshold <= desired_vx + 26'sd150;
        right_threshold <= desired_vx - 26'sd150;
        lift_threshold <= vy + 26'sd218;
        auto_left <= vx > left_threshold;
        auto_right <= vx < right_threshold;
        auto_up <= lift_threshold > desired_vy;
    end
    // Present the decision that the guidance calculation is using.
    assign auto_target = enabled ? next_target : 2'd0;
    assign controls = enabled ?
        {(lateral ? manual[2:1] : {auto_right, auto_left}), (manual[0] || auto_up)} : manual;
endmodule
