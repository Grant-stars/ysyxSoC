import "DPI-C" function byte unsigned psram_read(input int raddr);
import "DPI-C" function void psram_write(input int waddr, input byte unsigned wdata);
module psram(
  input sck,
  input ce_n,
  inout [3:0] dio
);

  assign dio = (next_state == TRANS) ? (get_data ? psram_data[3:0] : psram_data[7:4])
				: 4'bz;
  
  reg [7:0] inst;
  reg [2:0] inst_count;
  reg [23:0] addr;
  reg [2:0] addr_count;
  reg [2:0] wait_count;
  reg qpi_inst_count;
  reg [2:0] state, next_state;
  parameter [2:0] IDLE = 0, REC_INST = 1, REC_ADDR = 2, WAIT = 3, TRANS = 4, WRITE = 5, REC_INST_QPI = 6;

  wire inst_ebh = inst==8'heb;
  wire inst_38h = inst==8'h38;
  wire inst_QPI = inst==8'h35;

  reg [7:0] psram_data;
  reg get_data;

  always @(*) begin
	  case(state)
		IDLE: begin
			if(~ce_n) next_state = QPI_mode ? REC_INST_QPI : REC_INST;
			else next_state = IDLE;
		end
		REC_INST: begin
			if(inst_count == 3'd7) begin
				if(inst_QPI) next_state = IDLE;
				else next_state = REC_ADDR;
			end
			else next_state = REC_INST;
		end
	    REC_ADDR: begin
			if(addr_count == 3'd5) begin
				if(inst_ebh) next_state = WAIT;
				else if(inst_38h) next_state = WRITE;
				else begin
					next_state = IDLE;
					sig_assert(0, "psram instruction not recognized!\n");
				end
			end
			else next_state = REC_ADDR;
	    end
		WAIT: begin
			if(wait_count == 3'd5) begin
				next_state = TRANS;
			end
			else next_state = WAIT;
		end
		TRANS: next_state = TRANS;
		WRITE: next_state = WRITE;
		REC_INST_QPI: begin
			if(qpi_inst_count == 1'b1) next_state = REC_ADDR;
			else next_state = REC_INST_QPI;
		end

	
		default: next_state = IDLE;
	  endcase
  	
  end


  always@(posedge sck or posedge ce_n)begin
	if(ce_n)begin
		state <= 0;
		inst <= 0;
		addr <= 0;
		inst_count <= 0;
		addr_count <= 0;
		wait_count <= 0;
		qpi_inst_count <= 0;
	end
	else begin
		state <= next_state;
		if(state == IDLE )begin
			if(next_state == REC_INST) inst <= {inst[6:0], dio[0]};
			else if(next_state == REC_INST_QPI) inst <= {inst[3:0], dio};
		end
		else if(state == REC_INST) begin
			if(next_state!=REC_ADDR) inst <= {inst[6:0], dio[0]};
			inst_count <= inst_count + 3'd1;

			if(next_state == REC_ADDR) begin
				addr <= {addr[19:0], dio[3:0]};
			end
		end
		else if(state == REC_INST_QPI) begin
			if(next_state!=REC_ADDR) inst <= {inst[3:0], dio};
			qpi_inst_count <= ~qpi_inst_count;
			if(next_state == REC_ADDR) begin
				addr <= {addr[19:0], dio[3:0]};
			end
		end
		else if(state == REC_ADDR) begin
			inst_count <= 0;
			if(next_state == REC_ADDR) addr <= {addr[19:0], dio[3:0]};
			addr_count <= addr_count + 3'd1;
		end
		else if(state == WAIT) begin
			addr_count <= 0;
			wait_count <= wait_count + 3'd1;
		end
		else if(state == WRITE) begin
			if(write_flag) addr <= addr + 24'd1;
		end

		if(next_state == TRANS) begin
			if(~get_data)begin
				addr <= addr + 24'd1;
			end
		end
	end
  end

  always @(negedge sck or posedge ce_n) begin
	  if(ce_n) begin
	  	psram_data <= 0;
		get_data <= 1'b1;
	  end
	else begin
		if((next_state == TRANS))begin
			if(get_data) psram_data <= psram_read({8'b0, addr});
			get_data <= ~get_data;
		end
	end
  end

  reg [3:0] write_data_high;
  reg write_flag;

  always @(posedge sck or posedge ce_n) begin
	  if(ce_n)begin
	    write_data_high <= 0;
		write_flag <= 0;
	  end
	  else if (next_state == WRITE) begin
		write_flag <= ~write_flag;
		if(~write_flag) write_data_high <= dio;
		else psram_write({8'b0, addr}, {write_data_high, dio});
	  end
  end

  reg QPI_mode;
  always @(posedge sck) begin
	 if((inst==8'b00011010) && (dio[0]==1'b1)) QPI_mode <= 1'b1;
  end
  
endmodule
