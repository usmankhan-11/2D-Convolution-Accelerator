module Conv #(
//parameter  INW    = 18,
////parameter  INW    = 12,
//parameter  R      = 9,
//parameter  C      = 8,
//parameter  MAXK   = 5,
//
parameter  INW    = 24,
parameter  R      = 16,
parameter  C      = 17,
parameter  MAXK   = 9,

localparam X_ADDR_BITS = $clog2(R*C) ,								//number of bits needed to store X
localparam W_ADDR_BITS = $clog2(MAXK*MAXK), 						//number of bits needed to store W
localparam OUTW   = $clog2(MAXK*MAXK*(128'd1 << (2*INW-2)) + (1<<(INW-1))) + 1,  //Output Bits MAC
localparam K_BITS = $clog2(MAXK+1)
)(
input             clk,
input             reset,

input  [INW-1:0]  INPUT_TDATA,					//input data
input             INPUT_TVALID,					//input valid
input  [K_BITS:0] INPUT_TUSER,
output            INPUT_TREADY,

output [OUTW-1:0] OUTPUT_TDATA,					//output data
output            OUTPUT_TVALID,				//output valid
input             OUTPUT_TREADY
);

 logic                       inputs_loaded;					//from input_mems //1 when inputs are done loading	
 logic                       compute_finished;				//to input_mems //1 to load the next ones
 logic [K_BITS-1:0]          K;								//kernel size
 logic signed [INW-1:0]      B; 							//BiasVa lue
 logic [X_ADDR_BITS-1:0]    X_read_addr;					//addr  X
 logic signed [INW-1:0]       X_data;						//data
 logic [W_ADDR_BITS-1:0] W_read_addr;						//addr w
 logic signed [INW-1:0]        W_data;						//kernel
 logic              mac_init_acc;							//load bias
 logic                 mac_input_valid;
 logic signed [OUTW-1:0] mac_out;							//mac output
 logic fifo_in_valid;
 logic fifo_in_ready;
 logic [$clog2(R):0]     r;					//rows and columns for the loop
 logic [$clog2(C):0]   c;
 logic [$clog2(MAXK+1)-1:0] i;				//rows and columns of the kernel
 logic [$clog2(MAXK+1)-1:0] j;
 logic [$clog2(R):0] Rout;
 logic [$clog2(C):0] Cout;					//output rows and columns
 logic mem_wait;						// wait a cycle for the mem to read data
 logic mac_wait;  				// mac 1 cycle delay/pipeline
 
 //////////////////////////////////////////////////
 
 assign Rout = R - K + 1;
 assign Cout = C - K + 1;						//output sizes
 assign X_read_addr = (r + i) * C + (c + j);		//memory mapping//rows first
 assign W_read_addr = i * K + j;
 
enum logic [1:0] {IDLE,READ,WRITE,DONE } state;		//FSM
 /////////////////////////////////////////////////  
always_comb 
begin
    mac_init_acc = 0;
    mac_input_valid = 0;
    fifo_in_valid = 0;
    compute_finished = 0;
if (state == READ && mem_wait && i == 0 && j == 0) 
    mac_init_acc = 1;									//1 when computing the first result//add bias

if (state == READ && !mem_wait)///valid data for mac after mem delay
    mac_input_valid = 1;

if (state == WRITE && !mac_wait) 		// valid fifo input 
 fifo_in_valid = 1;
    
if (state == DONE) 					// done //load the next
    compute_finished = 1;
end



always_ff @(posedge clk)
begin

if (reset) 
begin
  state <= IDLE;
  r <= 0;
  c <= 0;									//RESET
  i <= 0;
  j <= 0;
  mem_wait <= 0;
  mac_wait <= 0;
end

else 
begin
case (state)

IDLE: 
begin
if (inputs_loaded) 
begin
 r <= 0;
 c <= 0;								//IDLE 
 i <= 0;
 j <= 0;
 mem_wait <= 1;							//to create a cycle delay 
 state <= READ;
end
end


READ: 
begin							//NESTED LOOPS COMPUTATION
if (mem_wait)
mem_wait <= 0;// Wait for memory// do nothing this cycle 

else
 begin
if (j == K-1) begin                                                 //last column
j <= 0;
if (i == K-1) begin                                             //last row //Done with the K*K
mac_wait <= 1;  // Need to wait for MAC
state <= WRITE;
end 
else 
begin
i <= i + 1;					//increment row
mem_wait <= 1;				// 1 cycle to read//delay to match the memory read latency
end
end 
else 
begin
    j <= j + 1;				// increment column
    mem_wait <= 1;			// 1 cycle to read
end
end
end

WRITE: 
begin
if (mac_wait)
    mac_wait <= 0;			 // Wait for MAC pipeline to finish
else 
begin

if (fifo_in_ready) begin    // write to FIFO// when fifo is ready
if (c == Cout-1) begin				// output column back to starting line
c <= 0;
if (r == Rout-1) begin					// last output row //move to DONE
state <= DONE;
end 
else 
begin
r <= r + 1;					//increment R
 i <= 0;
 j <= 0;
 mem_wait <= 1;				//1 cycle mem wait
 state <= READ;
end
end 
else 
begin
 c <= c + 1;				// increment C
 i <= 0;
j <= 0;
 mem_wait <= 1;
 state <= READ;
end
end
end
end

DONE: 
begin
state <= IDLE;  // move to IDLE when done
end

endcase
end
end


///////////////////////////////////////////////////////////////////////////
///////////////MODULE INSTANCES

input_mems #(
    .INW(INW), 
	.R(R), 
	.C(C), 
	.MAXK(MAXK)
) memory (													// Memory
    .clk(clk),
	.reset(reset),
    .AXIS_TDATA(INPUT_TDATA),
    .AXIS_TVALID(INPUT_TVALID),
    .AXIS_TUSER(INPUT_TUSER),
    .AXIS_TREADY(INPUT_TREADY),
    .inputs_loaded(inputs_loaded),
    .compute_finished(compute_finished),
    .K(K),
	.B(B),
    .X_read_addr(X_read_addr),
	.X_data(X_data),
    .W_read_addr(W_read_addr),
	.W_data(W_data)
);

mac_pipe #(
    .INW(INW), .OUTW(OUTW)
) mac (																	//MAc
  .input0(X_data),
  .input1(W_data),
  .init_value(B),
  .out(mac_out),
  .clk(clk),
  .reset(reset),
  .init_acc(mac_init_acc),
  .input_valid(mac_input_valid)
);

fifo_out #(
    .OUTW(OUTW), 
	.DEPTH(C-1)
) fifo (
  .clk(clk), 
  .reset(reset),
  .IN_AXIS_TDATA(mac_out),					// FIFO
  .IN_AXIS_TVALID(fifo_in_valid),
  .IN_AXIS_TREADY(fifo_in_ready),
  .OUT_AXIS_TDATA(OUTPUT_TDATA),
  .OUT_AXIS_TVALID(OUTPUT_TVALID),
  .OUT_AXIS_TREADY(OUTPUT_TREADY)
);

endmodule
