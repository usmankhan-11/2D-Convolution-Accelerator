module input_mems #( 
parameter INW  = 10, 
parameter R    = 15, 
parameter C    = 13, 
parameter MAXK = 7,
//parameter INW  = 24, 
//parameter R    = 9, 
//parameter C    = 8, 
//parameter MAXK = 4,      

localparam K_BITS      = $clog2(MAXK+1), 
localparam X_ADDR_BITS = $clog2(R*C), 
localparam W_ADDR_BITS = $clog2(MAXK*MAXK) 
)(                     
 
input            clk, reset, 
input [INW-1:0]  AXIS_TDATA, 
input            AXIS_TVALID, 
input [K_BITS:0] AXIS_TUSER,   
output logic     AXIS_TREADY,      
output logic                  inputs_loaded, 
input                         compute_finished,  
output logic [K_BITS-1:0]     K,  
output logic signed [INW-1:0] B,  
input [X_ADDR_BITS-1:0]       X_read_addr, 
output logic signed [INW-1:0] X_data, 
input [W_ADDR_BITS-1:0]       W_read_addr, 
output logic signed [INW-1:0] W_data   
);

///////////////////////////////////////////////////////////////

// Internal signals 


logic [$clog2(MAXK+1)-1:0] TUSER_K; //Kernel size
logic              new_W;            //Decides whether to use Old or new B and K

	
enum logic [2:0] { IDLE, LOAD_W, LOAD_B, LOAD_X, DONE } state;    ///FSM States

logic [K_BITS-1:0]       k_reg;     //stores TUSER_K
logic signed [INW-1:0]   b_reg;     // Bias Value
logic [W_ADDR_BITS-1:0]  w_counter; // write counter >> kernel>>starts at 1
logic [X_ADDR_BITS-1:0]  x_counter; // write counter >> input>>starts at 1
logic                    x0_done;   // tracks whether X[0] has been written
logic [2*K_BITS:0]       K_sq;      // K squared
logic [W_ADDR_BITS-1:0]  w_last_addr; // last addr of Kernel mem
logic [W_ADDR_BITS-1:0]  w_addr;    ///weight aaddr
logic [X_ADDR_BITS-1:0]  x_addr;    ///input X addr
logic                    w_wren, x_wren; ////write enable
logic                    valid_in;  //valid input && memory ready
logic                    do_w0, do_x0; // write enable for weight and input mem first addr
logic [X_ADDR_BITS-1:0]  last_x;    // last addr of input matrix


////////////////////////////////////////////////////////////////////////


assign K = k_reg; // Kernel size K into K
assign B = b_reg; //bias

assign TUSER_K = AXIS_TUSER[$clog2(MAXK+1):1]; // K part of the AXIS_TUSER 
assign new_W   = AXIS_TUSER[0];                // [0] bit for FSM (use new or old wieghts)
assign w_last_addr = (k_reg*k_reg) - 1;  //// last addr
assign last_x = (R*C) - 1;               //last addr of X
assign inputs_loaded = (state == DONE);   //inputs are done loading//further processing

////////////////////////////////////////////////////////////////////////




// Control logic

always_comb begin
AXIS_TREADY = (!reset) && (state != DONE);     // Not ready if reset or Done
valid_in = AXIS_TVALID && AXIS_TREADY;         //handshake happening

do_w0 = (state == IDLE) && valid_in && new_W;  // First weight write enable new kernel
do_x0 = (state == IDLE) && valid_in && !new_W; //First input write enable old weights
end

//////////////////////////////////////////////////////////////



// Address counters//logic
always_comb 
begin
if (state == DONE)         w_addr = W_read_addr;
else if (do_w0)            w_addr = 0;          //write to addr 0
else if (state == LOAD_W)  w_addr = w_counter;  // start writing at address w_counter /
else                       w_addr = 0;
w_wren = do_w0 || (state == LOAD_W && valid_in); //write enable  W
end
    
always_comb 
begin
if (state == DONE)                          x_addr = X_read_addr;
else if (do_x0)                             x_addr = 0;       
else if (state == LOAD_X && !x0_done)       x_addr = 0;       // first input 
else if (state == LOAD_X)                   x_addr = x_counter; // write at x_addr
else                                        x_addr = 0;
x_wren = (state == LOAD_X && valid_in) || do_x0; //write enable for inputs mem
end

//////////////////////////////////////////////////////////////


// FSM logic
always_ff @(posedge clk)
begin
if (reset) begin
state       <= IDLE;
k_reg       <= 0;        
b_reg       <= 0;
w_counter   <= 0; //reset everything
x_counter   <= 0;
x0_done     <= 0;
end else begin
case (state)

IDLE: begin
if (valid_in) begin
if (new_W) // new_W == 1   // load weight 	
begin 
k_reg      <= TUSER_K;   //kernel size
w_counter  <= 1;         // next W address
x0_done    <= 0;         // inputX[0] has not been stored
state      <= LOAD_W;
end else begin            // new_W == 0 reuse old kernel and B
x_counter  <= 1;          // next X address
x0_done    <= 1;          // X[0] written now in IDLE
state      <= LOAD_X;
end
end
end

LOAD_W: 
begin
if (valid_in) 
begin
if (w_counter == w_last_addr) 
begin    
w_counter <= 0;           
state     <= LOAD_B;      //weights done move to bias
end 
else 
begin
w_counter <= w_counter + 1;  //keep storing weight
end
end
end

LOAD_B: 
begin //load Bias 
if (valid_in) 
begin
b_reg      <= AXIS_TDATA;
x_counter  <= 1;           // next X address>>1
x0_done    <= 0;           // X0 not written yet
state      <= LOAD_X;
end
end

LOAD_X: 
begin 								// Write X and make sure X[0] is written first >> new_W=1 
if (valid_in) 
begin
if (!x0_done) 
begin
x0_done <= 1;
if (last_x == 0) 
begin 
state <= DONE;// if RC == 1 move to done immediately
end 
else 
begin
x_counter <= 1; // next time write X[1]
end
end 
else 
begin
if (x_counter == last_x) 
begin
x_counter <= 0; //reset counter at x_counter==last_x
state     <= DONE; //move to done
end 
else 
begin
x_counter <= x_counter + 1;
end
end
end
end

DONE: 
begin
if (compute_finished) 
begin
state      <= IDLE;
w_counter  <= 0; //Inputs_loaded
x_counter  <= 0;
x0_done    <= 0;
end
end

default: state <= IDLE;
endcase
end
end




//////////////////////////////////////////////////////////////


// Memories

memory #(.WIDTH(INW), .SIZE(MAXK*MAXK)) w_mem 
(
.data_in (AXIS_TDATA),
.data_out(W_data), //weight mem
.addr    (w_addr),
.clk     (clk),
.wr_en   (w_wren)
);

memory #(.WIDTH(INW), .SIZE(R*C)) x_mem 
(
.data_in (AXIS_TDATA),
.data_out(X_data), //Input matrix mem			
.addr    (x_addr),
.clk     (clk),
.wr_en   (x_wren)
);


endmodule
