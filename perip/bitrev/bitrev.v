module bitrev (
  input  sck,
  input  ss,
  input  mosi,
  output miso
);
  reg [7:0] shift;
  reg [7:0] shift_test;
  reg [1:0] state, next_state;
  reg [3:0] count;
  parameter [1:0] IDLE = 0, REC = 1, TRANS = 2;

  assign shift_test = {shift[6:0], mosi};

  always@(*)begin
	case(state)
		IDLE: begin
			if(~ss) next_state = REC;
			else next_state = IDLE;
		end
		REC: begin
			if(count==7) next_state = TRANS;
			else next_state = REC;
		end
		TRANS: begin
			if(count==1) next_state = IDLE;
			else next_state = TRANS;
		end
		default: next_state = IDLE;	

	endcase
  end

  always@(posedge sck or posedge ss)begin
	if(ss)begin
		count <= 0;
		shift <= 8'b11111111;
		state <= 0;
	end
	else begin
		state <= next_state;
		if(state == REC) begin
			count <= count + 1;
			shift <= shift_test;
		end
		else if(state == IDLE && next_state == REC)begin
			count <= count + 1;
			shift <= shift_test;
		end
		else if(state == TRANS)begin
			count <= count -1;
			shift <= {1'b0, shift[7:1]};
		end
	end
  end


  assign miso = (state==TRANS) ? shift[0] : 1'b1;
endmodule
