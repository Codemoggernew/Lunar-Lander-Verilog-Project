// Deterministic sv2v v0.0.13 conversion of the existing Lunar Scout RTL.
module pilot_sqrt (
	clk,
	number,
	root
);
	input wire clk;
	input wire [31:0] number;
	output wire [15:0] root;
	wire [31:0] digits [0:16];
	wire [17:0] remainder [0:16];
	wire [15:0] partial [0:16];
	assign digits[0] = number;
	assign remainder[0] = 0;
	assign partial[0] = 0;
	genvar _gv_i_1;
	generate
		for (_gv_i_1 = 0; _gv_i_1 < 16; _gv_i_1 = _gv_i_1 + 1) begin : digit
			localparam i = _gv_i_1;
			wire [17:0] shifted = {remainder[i][15:0], digits[i][31:30]};
			wire [17:0] trial = {partial[i], 2'b01};
			wire fits = shifted >= trial;
			reg [31:0] next_digits;
			reg [17:0] next_remainder;
			reg [15:0] next_partial;
			always @(posedge clk) begin
				next_digits <= digits[i] << 2;
				next_remainder <= (fits ? shifted - trial : shifted);
				next_partial <= {partial[i][14:0], fits};
			end
			assign digits[i + 1] = next_digits;
			assign remainder[i + 1] = next_remainder;
			assign partial[i + 1] = next_partial;
		end
	endgenerate
	assign root = partial[16];
endmodule
