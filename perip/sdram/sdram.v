import "DPI-C" function shortint unsigned sdram_read(
	input byte unsigned chip_id,
    input byte unsigned bank,
    input shortint unsigned row,
    input shortint unsigned column
);

import "DPI-C" function void sdram_write(
	input byte unsigned chip_id,
    input byte unsigned bank,
    input shortint unsigned row,
    input shortint unsigned column,
    input shortint unsigned data,
	input byte unsigned mask
);


module sdram #(
	parameter byte unsigned CHIP_ID = 0
)(
  input        clk,
  input        cke,
  input        cs,
  input        ras,
  input        cas,
  input        we,
  input [12:0] a,
  input [ 1:0] ba,
  input [ 1:0] dqm,
  inout [15:0] dq
);
  
  reg [1:0] bank_addr;
  reg [12:0] row_addr [0:3];
  reg [12:0] column_addr;
  reg [1:0] state;
  reg [1:0] nstate;
  localparam IDLE = 0, READ = 2'd1, WRITE = 2'd2;

  always @(*) begin
  	case(state)
		IDLE: begin
			if(cmd_read) nstate = READ;
			else if(cmd_write) begin
				if(Burst_lenth == 1) nstate = IDLE;
				else nstate = WRITE;
			end
			else nstate = IDLE;
		end
		READ: begin
			if(cmd_terminate) nstate = IDLE;
			else if(cmd_write) nstate = WRITE;
			else if(read_counter==0) nstate = IDLE;
			else nstate = READ;
		end
		WRITE: begin
			if(cmd_terminate) nstate = IDLE;
			else if(cmd_read) nstate = READ;
			else if(write_counter==1) nstate = IDLE;
			else nstate = WRITE;
		end
		default: nstate = IDLE;
	endcase
  end

  always @(posedge clk) begin
	  if(cke)
		  state <= nstate;
  end

  //LMR
  reg [12:0] MR;
  wire cmd_LMR = ~(cs | ras | cas | we);
  wire [3:0] Burst_lenth = MR[2:0] == 3'b000 ? 4'd1 :
						   MR[2:0] == 3'b001 ? 4'd2 :
						   MR[2:0] == 3'b010 ? 4'd4 :
						   MR[2:0] == 3'b011 ? 4'd8 : 0;
  wire [2:0] CAS_latency = MR[6:4];
  always @(posedge clk) begin
	  if(cke)begin
		if(cmd_LMR && (~(|ba)) && (state==IDLE))
			MR <= a;
	  end
  end

  //BURST TERMINATE
  wire cmd_terminate = ((~cs) & ras & cas & (~we));

  //ACTIVE:
  wire cmd_active = ((~cs) & (~ras) & cas & we);
  always @(posedge clk) begin
	  if(cke)begin
	  	if(cmd_active && (state==IDLE))
			row_addr[ba] <= a;
	  end
  end

  //READ:
  reg [3:0] dqm_reg;
  reg [3:0] read_counter;
  reg [15:0] read_data;
  wire cmd_read = ((~cs) & ras & (~cas) & we);
  always @(posedge clk) begin
	  if(cke) begin
		  if(cmd_read) begin
			  column_addr <= a;
			  bank_addr <= ba;
			  read_counter <= Burst_lenth + CAS_latency - 4'd2;
			  write_counter <= 0;
			  dqm_reg <= {dqm_reg[1:0], dqm};
		  end
		  else if(cmd_write) begin
			  column_addr <= a + 1;
			  bank_addr <= ba;
			  read_counter <= 0;
			  write_counter <= Burst_lenth - 4'd1;
		  end
		  else if(nstate==READ) begin
			  dqm_reg <= {dqm_reg[1:0], dqm};
			  read_counter <= read_counter - 1;
			  if((read_counter<=Burst_lenth) && (read_counter>0)) column_addr <= column_addr + 1;
		  end
		  else if(nstate==WRITE) begin
			  write_counter <= write_counter - 1;
			  column_addr <= column_addr + 1;
		  end
	  end
  end

  always @(posedge clk) begin
	  if(cke) begin
		if((read_counter<=Burst_lenth) && (read_counter>0)) begin
		    read_data <= sdram_read(CHIP_ID, {6'b0, bank_addr}, {3'b0, row_addr[bank_addr][12:0]}, {7'b0, column_addr[8:0]});
		end
	  end
  end


  //WRITE
  wire cmd_write = ((~cs) & ras & (~cas) & (~we));
  reg [3:0] write_counter;
  always @(posedge clk) begin
	  if(cke) begin
		  if(cmd_write) begin
			sdram_write(CHIP_ID, {6'b0, ba}, {3'b0, row_addr[ba][12:0]}, {7'b0, a[8:0]}, dq, {6'b0, dqm});
		  end
		  else if(state==WRITE) begin
			sdram_write(CHIP_ID, {6'b0, bank_addr}, {3'b0, row_addr[bank_addr][12:0]}, {7'b0, column_addr[8:0]}, dq, {6'b0, dqm});
		  end

	  end
  end
  
    assign dq = ((state==READ) && (read_counter<Burst_lenth)) ?
		({(dqm_reg[3] ? 8'bz : read_data[15:8]), (dqm_reg[2] ? 8'bz : read_data[7:0])})
		: 16'bz;
endmodule
