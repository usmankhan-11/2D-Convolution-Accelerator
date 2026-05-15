/////Part 5



module Conv #(
parameter  INW    = 18,
//parameter  INW    = 12,
parameter  R      = 9,
parameter  C      = 8,
parameter  MAXK   = 5,
//
//parameter  INW    = 24,
//parameter  R      = 16,
//parameter  C      = 17,
//parameter  MAXK   = 9,

parameter  NUM_MACS = 4,                                            //number of parallel MACs
localparam X_ADDR_BITS = $clog2(R*C) ,								//number of bits needed to store X
localparam W_ADDR_BITS = $clog2(MAXK*MAXK), 						//number of bits needed to store W
localparam OUTW   = $clog2(MAXK*MAXK*(128'd1 << (2*INW-2)) + (1<<(INW-1))) + 1,  //Output Bits MAC
localparam K_BITS = $clog2(MAXK+1)
)(
input             clk,
input             reset,

input  [INW-1:0]  INPUT_TDATA,                      //input data
input             INPUT_TVALID,                     //input valid
input  [K_BITS:0] INPUT_TUSER,
output            INPUT_TREADY,

output [OUTW-1:0] OUTPUT_TDATA,                     //output data
output            OUTPUT_TVALID,                    //output valid
input             OUTPUT_TREADY
);

 logic                       inputs_loaded;                         //from input_mems //1 when inputs are done loading    
 logic                       compute_finished;                      //to input_mems //1 to load the next ones
 logic [K_BITS-1:0]          K;                                     //kernel size
 logic signed [INW-1:0]      B;                                     //BiasValue
 logic [X_ADDR_BITS-1:0]     X_read_addr [0:NUM_MACS-1];           //addr X for each mac 
 logic signed [INW-1:0]      X_data [0:NUM_MACS-1];                //data for each Mac
 logic [W_ADDR_BITS-1:0]     W_read_addr [0:NUM_MACS-1];           //addr W for each Mac
 logic signed [INW-1:0]      W_data [0:NUM_MACS-1];                //kernel data for each mac
 logic [NUM_MACS-1:0]        mac_init_acc;                          //load bias for each mac //4bits
 logic [NUM_MACS-1:0]        mac_input_valid;                       //valid signal for each Max
 logic signed [OUTW-1:0]     mac_out [0:NUM_MACS-1];               //mac output of each mac
 logic fifo_in_valid;
 logic fifo_in_ready;
 logic [$clog2(R):0]         r;                                     //rows and columns for the loop
 logic [$clog2(C):0]         c;                                     //c increments by NUM_MACS//by 4 
 logic [$clog2(MAXK+1)-1:0]  i;                                     //rows and columns of the kernel (i j)
 logic [$clog2(MAXK+1)-1:0]  j;
logic [$clog2(R):0] Rout;
 logic [$clog2(C):0] Cout;                                          //output rows and columns
 logic mem_wait;                                                    //wait a cycle for the mem to read data
 logic [3:0] mac_wait;                                      //mac pipeline delay counter//6=4pipeline+ 2 regs at input and output
 logic [1:0] mac_wr_cnt;                                  //which MAC output to write 0-3
 logic [NUM_MACS-1:0] macs_active;                                  //which MAcs are active
 //////////////////////////////////////////////////////////////////////
 
 assign Rout = R - K + 1;
 assign Cout = C - K + 1;                                           //output sizes

assign X_read_addr[0] = (r + i) * C + (c + 0 + j);					//Each MAC processes a different column c
assign X_read_addr[1] = (r + i) * C + (c + 1 + j);                  //c+1
assign X_read_addr[2] = (r + i) * C + (c + 2 + j);					//c+2
assign X_read_addr[3] = (r + i) * C + (c + 3 + j);					//c+3

assign W_read_addr[0] = i * K + j;									
assign W_read_addr[1] = i * K + j;
assign W_read_addr[2] = i * K + j;
assign W_read_addr[3] = i * K + j;

assign macs_active[0] = (c + 0 < Cout);							///which MACs are active based on remaining columns // 
assign macs_active[1] = (c + 1 < Cout);
assign macs_active[2] = (c + 2 < Cout);
assign macs_active[3] = (c + 3 < Cout);
 
enum logic [1:0] {IDLE, READ, WRITE, DONE} state;                 //FSM
//////////////////////////////////////////////////////////////////////////////////   
always_comb 
begin
  mac_init_acc = 0;
  mac_input_valid = 0;
  fifo_in_valid = 0;
  compute_finished = 0;    
if (state == READ && mem_wait && i == 0 && j == 0) 
    mac_init_acc = macs_active;                                 //1 when computing the first result//add bias//for all active macs
	
if (state == READ && !mem_wait)                       ///valid data for all maccs
    mac_input_valid = macs_active;

if (state == WRITE && !mac_wait && macs_active[mac_wr_cnt]) 		// valid fifo data of the active mac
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
  c <= 0;                                                           //RESET
  i <= 0;
  j <= 0;
  mem_wait <= 0;
  mac_wait <= 0;
  mac_wr_cnt <= 0;
end

else 
begin
case (state)

IDLE: 
begin
if (inputs_loaded) 
begin
 r <= 0;
 c <= 0;                                                            //IDLE 
 i <= 0;
 j <= 0;
 mem_wait <= 1;                                                     //to create a cycle delay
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
if (i == K-1) begin                                             //last row //Done with the K*K for all parallel MACs
  mac_wait <= 6;                                              //Need to wait for MAC pipeline//6 cycles
  mac_wr_cnt <= 0;                                  //mac output write counter to 0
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
if (mac_wait > 0)
    mac_wait <= mac_wait - 1;                           //Wait for MAC pipeline to finish//6 cycles
else 
begin
if (fifo_in_ready && macs_active[mac_wr_cnt]) begin  //write to FIFO//when fifo is ready 

if (mac_wr_cnt == NUM_MACS-1 || !macs_active[mac_wr_cnt + 1]) begin  //last active MAC output
mac_wr_cnt <= 0;                              //reset counter for next block

//Move to next set of columns
if (c + NUM_MACS >= Cout) begin                         // output column back to starting line
c <= 0;                                             
if (r == Rout-1) begin                              //last output row //move to DONE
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
 c <= c + NUM_MACS;                                  //increment C by NUM_MACS//4 per block
 i <= 0;
 j <= 0;
 mem_wait <= 1;
 state <= READ;
end
end 
else 
begin
    mac_wr_cnt <= mac_wr_cnt + 1;       //Move to next MAC output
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
) memory (                                                          //Memory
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
   .X_read_addr_0(X_read_addr[0]), .X_data_0(X_data[0]),
   .X_read_addr_1(X_read_addr[1]), .X_data_1(X_data[1]),
   .X_read_addr_2(X_read_addr[2]), .X_data_2(X_data[2]),
   .X_read_addr_3(X_read_addr[3]), .X_data_3(X_data[3]),
   .W_read_addr_0(W_read_addr[0]), .W_data_0(W_data[0]),
   .W_read_addr_1(W_read_addr[1]), .W_data_1(W_data[1]),
   .W_read_addr_2(W_read_addr[2]), .W_data_2(W_data[2]),
   .W_read_addr_3(W_read_addr[3]), .W_data_3(W_data[3])
);

//Instantiate NUM_MACS parallel MACs
genvar g;
generate
for (g = 0; g < NUM_MACS; g++) begin : mac_array
  mac_pipe #(
      .INW(INW), .OUTW(OUTW)
  ) mac (                                                     //MAC
     .input0(X_data[g]), 
     .input1(W_data[g]),
     .init_value(B), 
     .out(mac_out[g]),
     .clk(clk), 
     .reset(reset),
     .init_acc(mac_init_acc[g]),
     .input_valid(mac_input_valid[g])
  );
end
endgenerate

fifo_out #(
    .OUTW(OUTW), 
    .DEPTH(C-1)
) fifo (
  .clk(clk), 
  .reset(reset),
  .IN_AXIS_TDATA(mac_out[mac_wr_cnt]),                   //FIFO//Mux between NUM_MACS MAC outputs
  .IN_AXIS_TVALID(fifo_in_valid),
  .IN_AXIS_TREADY(fifo_in_ready),
  .OUT_AXIS_TDATA(OUTPUT_TDATA),
  .OUT_AXIS_TVALID(OUTPUT_TVALID),
  .OUT_AXIS_TREADY(OUTPUT_TREADY)
);

endmodule