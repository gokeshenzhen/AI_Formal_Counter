
module cnt_abstract_eg (input logic clk,
			input logic rst_n,
			output logic A,
			output logic B,
			output logic C,
			output logic D
			);

	logic [31:0] cntr; //Giant counter
	
	wire cntr_full = &cntr;

	always @ ( posedge clk or negedge rst_n)
		begin
			if ( ~rst_n)
				begin
					cntr <= 0;
					A <= 1'b0;
					B <= 1'b0;
					C <= 1'b0;
					D <= 1'b0;
				end
			else
				begin
					cntr <= cntr + 1;
					
					if ( cntr == ((2**23) - 19346 ) )
						A <= 1'b1;

					if ( cntr == ((2**28) - 28311 ) )
						B <= 1'b1;
		
				end
		end

endmodule


module cnt_abstract_eg_checker (
	input logic clk,
	input logic rst_n,
	input logic A,
	input logic B,
	input logic C,
	input logic D,
	input logic [31:0] cntr
);

	default clocking @(posedge clk); endclocking
	default disable iff (!rst_n);

	// C is always 0 after reset
	prop_c_always_zero: assert property (C == 1'b0);

	// D is always 0 after reset
	prop_d_always_zero: assert property (D == 1'b0);

	// A stays high once set
	prop_a_stable: assert property (A |=> A);

	// B stays high once set
	prop_b_stable: assert property (B |=> B);

	// A is set one cycle after cntr reaches the threshold
	prop_a_set: assert property (cntr == ((2**23) - 19346) |=> A);

	// B is set one cycle after cntr reaches the threshold
	prop_b_set: assert property (cntr == ((2**28) - 28311) |=> B);

endmodule


bind cnt_abstract_eg cnt_abstract_eg_checker u_checker (
	.clk(clk),
	.rst_n(rst_n),
	.A(A),
	.B(B),
	.C(C),
	.D(D),
	.cntr(cntr)
);
