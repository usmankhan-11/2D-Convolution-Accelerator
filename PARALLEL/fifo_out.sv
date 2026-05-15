module fifo_out #(
    parameter OUTW  = 24,
    parameter DEPTH = 19,
    localparam LOGDEPTH = $clog2(DEPTH)
)(
    input  		                clk,
    input  		                reset,
    input  		 [OUTW-1:0]     IN_AXIS_TDATA,
    input       	            IN_AXIS_TVALID,
    output logic                IN_AXIS_TREADY,
    output logic [OUTW-1:0]     OUT_AXIS_TDATA,
    output logic                OUT_AXIS_TVALID,
    input            	        OUT_AXIS_TREADY
);
    
	
logic [LOGDEPTH-1:0] wr_addr;		//write address
logic [LOGDEPTH-1:0] rd_addr;		//read address
logic [LOGDEPTH-1:0] rd_addr_reg;   // Registered version
logic [OUTW-1:0]     mem_dout;		//Fifo Mem Output// tied to OUT_AXIS_TDATA 
logic [LOGDEPTH:0]   occupancy;		//Fifo Occupancy
logic                wr_en;			//write Enable
logic                rd_en;			//Read Enable
    
    
    



assign wr_en = IN_AXIS_TVALID && IN_AXIS_TREADY;      // Write enable >>if both input is valid and fifo is ready to accept data 
assign rd_en = OUT_AXIS_TVALID && OUT_AXIS_TREADY;	// Read enable >> if there is a valid output and and ready is 1  
assign IN_AXIS_TREADY = (occupancy < DEPTH) || rd_en; // fifo ready signal >> if fifo is not full or read enable is 1 >> valid data available
assign OUT_AXIS_TVALID = (occupancy > 0);			// valid output if fifo occupancy > 0

assign OUT_AXIS_TDATA = mem_dout;    // mem_dout > module output
    
   
   
always_ff @(posedge clk)
begin
if (reset)
	wr_addr <= 0;
else if (wr_en) begin
if (wr_addr == DEPTH - 1)						 // Write Address Counter
	wr_addr <= 0;
else
		wr_addr <= wr_addr + 1;
   end
   end
    
	
	
	
always_ff @(posedge clk) 
begin
if (reset)
 rd_addr_reg <= 0;
else if (rd_en) begin
 if (rd_addr_reg == DEPTH - 1)
	rd_addr_reg <= 0;										//wrap around 
 else
   rd_addr_reg <= rd_addr_reg + 1;							// Read Address Register
end
else if ((occupancy == 0) && wr_en) 
begin    
    rd_addr_reg <= wr_addr;									//// First write to empty FIFO // kept dropping the first word
end
end

always_comb 
begin
if (rd_en) 
begin
  if (rd_addr_reg == DEPTH - 1)
 rd_addr = 0;
  else
 rd_addr = rd_addr_reg + 1;					//Next Address >>lookahead
end 
else if ((occupancy == 0) && wr_en) 
begin
 rd_addr = wr_addr;								    // point to first write addr>>first word
end 
else 
begin
  rd_addr = rd_addr_reg;							// else use current address value
end
end



// Occupancy Counter

always_ff @(posedge clk) 
begin
if (reset)											
occupancy <= 0;
else 
begin
if(wr_en && rd_en == 0)
occupancy <= occupancy + 1;  // Write happens
else if(wr_en==0 && rd_en)
occupancy <= occupancy - 1;  // Read happens
else
occupancy <= occupancy;      // nothing happens
end
end
    

memory_dual_port #(
    .WIDTH(OUTW),
    .SIZE(DEPTH)
) mem (
    .data_in    (IN_AXIS_TDATA),
    .data_out   (mem_dout),
    .write_addr (wr_addr),				// Memory
    .read_addr  (rd_addr),    
    .clk        (clk),
    .wr_en      (wr_en)
);

   
endmodule