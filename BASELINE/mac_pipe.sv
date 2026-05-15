module mac_pipe #(
    parameter INW  = 16,
    parameter OUTW = 64
)(
    input  signed [INW-1:0]         input0, input1, init_value,
    output logic signed [OUTW-1:0]  out,
    input                           clk, reset, init_acc, input_valid
);

  logic signed [(2*INW)-1:0] mult; //multplication output 
  logic signed [(2*INW)-1:0] mult_reg;    // pipeline register output
  logic input_valid_d;  // // delayed enable 
  logic signed [OUTW-1:0] add_out; //addition output
  
  
  assign mult = input0 * input1;
  assign add_out = $signed(mult_reg);

  always_ff @(posedge clk) begin
    if (reset)
      mult_reg <= '0;
    else
      mult_reg <= mult;  // multplication goes into register
  end

  always_ff @(posedge clk) begin
    if (reset)
      input_valid_d <= 1'b0;
    else
      input_valid_d <= input_valid;				// valid delayed to match the pipeline
  end

  always_ff @(posedge clk) begin
    if (reset)
      out <= '0;
    else if (init_acc)
      out <= $signed(init_value);      
    else if (input_valid_d)
      out <= out + add_out;
  end

endmodule
