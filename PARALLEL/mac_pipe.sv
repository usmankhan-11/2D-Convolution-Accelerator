
//////PART 5////////


module mac_pipe #(
    parameter INW  = 16,
    parameter OUTW = 64
)(
    input  signed [INW-1:0]         input0, input1, init_value,
    output logic signed [OUTW-1:0]  out,
    input                           clk, reset, init_acc, input_valid
);

logic signed [INW-1:0] in0_reg, in1_reg;   //Registered Inputs
logic signed [(2*INW)-1:0] mult;   // multiplier output
logic signed [(2*INW)-1:0] mult_reg; // pipeline register output
logic [5:0] input_valid_d; // // delayed enable // 6cycles
logic signed [OUTW-1:0] add_out;//addition output

assign add_out = $signed(mult_reg);
  
  
always_ff @(posedge clk) begin
if (reset) begin
  in0_reg <= '0;
  in1_reg <= '0;
end
else begin
  in0_reg <= input0;						// Input registers
  in1_reg <= input1;
end
  end
  
  
always_ff @(posedge clk) begin
if (reset)
  mult_reg <= '0;
else
  mult_reg <= mult;      // multplication goes into register
end
  
always_ff @(posedge clk) begin
if (reset)
  input_valid_d <= 6'b0;
else
  input_valid_d <= {input_valid_d[4:0], input_valid};      // valid delayed to match the pipeline
end


always_ff @(posedge clk) begin
if (reset)
  out <= '0;
else if (init_acc)
  out <= $signed(init_value);
else if (input_valid_d[5])  
  out <= out + add_out;
end



DW02_mult_4_stage #(INW, INW) mult_inst (						
    .A(in0_reg),                        // DesignWare 4 stage pipelined 
    .B(in1_reg),
    .TC(1'b1),           
    .CLK(clk),
    .PRODUCT(mult)
  );
  
endmodule