// W/A/D are held controls. Keys 1 through 5 launch a mission, and R restarts it.
module trials_keys(
    input wire clk, reset, ps_clk, ps_data,
    output reg [2:0] held,
    output reg choose, retry,
    output reg [2:0] choice
);
    wire [10:0] frame;
    wire frame_ready, receiving, bit_edge, idle_high_edge;
    reg [1:0] receiver_reset_cycles;
    course_ps2_input receiver(
        .CLOCK_50(clk), .Resetn(!reset && receiver_reset_cycles == 0),
        .PS2_CLK(ps_clk), .PS2_DAT(ps_data), .frame(frame), .frame_ready(frame_ready),
        .receiving(receiving), .bit_edge(bit_edge), .idle_high_edge(idle_high_edge)
    );

    wire [7:0] code = frame[8:1];
    wire valid_frame = !frame[0] && frame[10] && (^frame[9:1]);
    reg released, extended;
    reg [5:0] command_held;
    reg [19:0] timeout_count;
    wire timeout = receiving ? timeout_count == 100000 : timeout_count == 1000000;

    task clear_keys;
        begin
            held <= 0;
            command_held <= 0;
            released <= 0;
            extended <= 0;
        end
    endtask

    always @(posedge clk) begin
        choose <= 0;
        retry <= 0;
        receiver_reset_cycles <= {1'b0, receiver_reset_cycles[1]};
        if (reset) begin
            clear_keys;
            receiver_reset_cycles <= 0;
            timeout_count <= 0;
            choice <= 3'd1;
        end else if (receiver_reset_cycles != 0) begin
            timeout_count <= 0;
        end else if (frame_ready) begin
            timeout_count <= 0;
            if (!valid_frame || code == 8'haa) clear_keys;
            else if (code == 8'he0) extended <= 1;
            else if (code == 8'hf0) released <= 1;
            else begin
                if (!extended) begin
                    case (code)
                        8'h1d: held[0] <= !released;
                        8'h1c: held[1] <= !released;
                        8'h23: held[2] <= !released;
                        8'h16: begin
                            choose <= !released && !command_held[0];
                            choice <= 3'd1;
                            command_held[0] <= !released;
                        end
                        8'h1e: begin
                            choose <= !released && !command_held[1];
                            choice <= 3'd2;
                            command_held[1] <= !released;
                        end
                        8'h26: begin
                            choose <= !released && !command_held[2];
                            choice <= 3'd3;
                            command_held[2] <= !released;
                        end
                        8'h25: begin
                            choose <= !released && !command_held[3];
                            choice <= 3'd4;
                            command_held[3] <= !released;
                        end
                        8'h2e: begin
                            choose <= !released && !command_held[4];
                            choice <= 3'd5;
                            command_held[4] <= !released;
                        end
                        8'h2d: begin
                            retry <= !released && !command_held[5];
                            command_held[5] <= !released;
                        end
                    endcase
                end
                released <= 0;
                extended <= 0;
            end
        end else if (bit_edge) begin
            if (idle_high_edge) receiver_reset_cycles <= 2'b10;
            timeout_count <= 0;
        end else if (receiving || released || extended) begin
            if (timeout) begin
                receiver_reset_cycles <= 2'b10;
                timeout_count <= 0;
                clear_keys;
            end else timeout_count <= timeout_count + 1'b1;
        end
    end
endmodule
