`timescale 1ns/1ps
module tb_final;
    reg clk=0, reset=0, tick=0;
    always #10 clk=~clk;
    reg [2:0] level=1, keys=0;
    reg [4:2] switches=0;
    wire loaded, auto_active, frame_ready;
    wire [1:0] result, target;
    wire [5:0] pickup_progress;
    wire signed [25:0] x,y;
    wire [16:0] fuel;
    reg [2:0] outbound [0:14999];
    integer level_index, scenario;
    wire [1:0] landed_surface;
    wire signed [9:0] pixel_x = x[25:16], pixel_y = y[25:16];
    trials_world dut (
        .clk(clk), .restart(reset), .tick(tick), .level(level), .settings(switches),
        .manual(keys), .fuel(fuel), .x(x), .y(y), .result(result), .loaded(loaded),
        .auto_active(auto_active), .frame_ready(frame_ready), .auto_target(target),
        .pickup_progress(pickup_progress)
    );
    wire [8:0] rx, pixel;
    wire [7:0] ry;
    wire valid;
    reg raster_reset=1, start=0;
    trials_raster raster(
        .clk(clk), .restart(raster_reset), .start(start), .level(level),
        .x(rx), .y(ry), .color(pixel), .valid(valid)
    );

    assign landed_surface = dut.flight.surface;

    task one_tick(input [2:0] controls);
        integer count;
        begin
            keys=controls;
            tick=1;
            @(negedge clk);
            tick=0;
            count=0;
            while (frame_ready !== 1 && count < 96) begin
                @(negedge clk);
                count=count+1;
            end
            if (frame_ready !== 1) $fatal(1,"frame tick timed out at level %0d",level);
            @(negedge clk);
        end
    endtask

    task flight(input integer mission,input integer interference);
        integer n, return_ticks;
        reg saw_dock, saw_hold, saw_divert;
        begin
            level=mission;
            switches=3'b100;
            reset=1;
            repeat (8) @(negedge clk);
            reset=0;
            repeat (19500) @(negedge clk);

            saw_dock=0;
            n=0;
            while (n<3000 && !loaded && result==0) begin
                if (auto_active !== 0) $fatal(1,"AUTO active before pickup at level %0d",level);
                one_tick(outbound[(mission-1)*3000+n]);
                if (pickup_progress>0) saw_dock=1;
                n=n+1;
            end
            if (!loaded || !saw_dock || result!=0)
                $fatal(1,"outbound failed level=%0d tick=%0d result=%0d x=%0d y=%0d fuel=%0d",
                    level,n,result,pixel_x,pixel_y,fuel);

            saw_hold=0;
            saw_divert=0;
            return_ticks=0;
            while (return_ticks<6000 && result==0) begin
                if (interference && return_ticks==100) switches=3'b101;
                if (interference && return_ticks==180) switches=3'b111;
                if (interference && return_ticks==360) switches=3'b101;
                one_tick(0);
                if (switches==3'b111 && target==0) saw_hold=1;
                if (switches==3'b101 && target==2) saw_divert=1;
                return_ticks=return_ticks+1;
            end
            if (result!=2 || landed_surface!=(interference ? 2'd2 : 2'd1) ||
                (interference && (!saw_hold || !saw_divert)))
                $fatal(1,"return failed level=%0d test=%0d result=%0d surface=%0d x=%0d y=%0d fuel=%0d target=%0d",
                    level,interference,result,landed_surface,pixel_x,pixel_y,fuel,target);
            $display("PASS level=%0d interference=%0d outbound=%0d return=%0d pad=%0d hold=%0d divert=%0d fuel=%0d",
                level,interference,n,return_ticks,landed_surface,saw_hold,saw_divert,fuel);
        end
    endtask

    task raster_check(input integer mission);
        integer n, pos;
        begin
            level=mission;
            raster_reset=1;
            @(negedge clk);
            raster_reset=0;
            start=1;
            @(negedge clk);
            start=0;
            n=0;
            pos=0;
            while (pos<76800 && n<400000) begin
                if (valid) begin
                    if (rx!==pos%320 || ry!==pos/320 || (^pixel)===1'bx)
                        $fatal(1,"raster pixel invalid level=%0d position=%0d x=%0d y=%0d",level,pos,rx,ry);
                    pos=pos+1;
                end
                @(negedge clk);
                n=n+1;
            end
            if (pos!=76800 || valid) $fatal(1,"incomplete raster level=%0d count=%0d",level,pos);
            $display("PASS raster level=%0d pixels=%0d",level,pos);
        end
    endtask

    initial begin
        $readmemh("sim/outbound.hex",outbound);
        for (level_index=1;level_index<=5;level_index=level_index+1)
            raster_check(level_index);
        raster_reset=1;
        for (scenario=0;scenario<2;scenario=scenario+1)
            for (level_index=1;level_index<=5;level_index=level_index+1)
                flight(level_index,scenario);
        $display("PASS all 10 flight scenarios and 5 raster frames");
        $finish;
    end
endmodule
