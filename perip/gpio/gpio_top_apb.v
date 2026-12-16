module gpio_top_apb(
  input         clock,
  input         reset,
  input  [31:0] in_paddr,
  input         in_psel,
  input         in_penable,
  input  [2:0]  in_pprot,
  input         in_pwrite,
  input  [31:0] in_pwdata,
  input  [3:0]  in_pstrb,
  output        in_pready,
  output [31:0] in_prdata,
  output        in_pslverr,

  output [15:0] gpio_out,
  input  [15:0] gpio_in,
  output [7:0]  gpio_seg_0,
  output [7:0]  gpio_seg_1,
  output [7:0]  gpio_seg_2,
  output [7:0]  gpio_seg_3,
  output [7:0]  gpio_seg_4,
  output [7:0]  gpio_seg_5,
  output [7:0]  gpio_seg_6,
  output [7:0]  gpio_seg_7
);

reg [15:0] led_reg;
reg [31:0] seg_reg;

/*
localparam  IDLE = 0, SETUP = 2'b01, READY = 2'b10;
reg state, next_state;



always @(*)begin
	case(state)
		IDLE: begin
			if(psel) next_state = SETUP;
			else next_state = IDLE;
		end

		SETUP: begin
			next_state = READY;
		end

		READY: begin
			next_state = IDLE;
		end
	endcase
end

always @(posedge clock) begin
	if(reset) state <= IDLE;
	else state <= next_state;
	
end
*/


wire new_req = in_psel & (!in_penable);

wire write_led = (in_paddr[3:0] == 4'h0);
wire read_switch = (in_paddr[3:0] == 4'h4) && (!in_pwrite);
wire write_seg = (in_paddr[3:0] == 4'h8);

assign in_pready = 1'b1;
assign in_pslverr = 0;

//switch
assign in_prdata = (read_switch) ? {16'b0, gpio_in} : 32'b0;

//led
assign gpio_out = led_reg;

//7-segment
bcd7seg seg0(.in(seg_reg[3:0]), .out(gpio_seg_0));
bcd7seg seg1(.in(seg_reg[7:4]), .out(gpio_seg_1));
bcd7seg seg2(.in(seg_reg[11:8]), .out(gpio_seg_2));
bcd7seg seg3(.in(seg_reg[15:12]), .out(gpio_seg_3));
bcd7seg seg4(.in(seg_reg[19:16]), .out(gpio_seg_4));
bcd7seg seg5(.in(seg_reg[23:20]), .out(gpio_seg_5));
bcd7seg seg6(.in(seg_reg[27:24]), .out(gpio_seg_6));
bcd7seg seg7(.in(seg_reg[31:28]), .out(gpio_seg_7));


always @(posedge clock) begin
	if(reset) begin
		led_reg <= 0;
		seg_reg <= 0;
	end
	else begin
		if(new_req && in_pwrite) begin
            if(write_led) led_reg <= (in_pstrb[1:0] == 2'b11) ? in_pwdata[15:0] :
								     (in_pstrb[1:0] == 2'b01) ? {led_reg[15:8], in_pwdata[7:0]} :
									 (in_pstrb[1:0] == 2'b10) ? {in_pwdata[15:8], led_reg[7:0]} :
									 led_reg;
            else if(write_seg)
				seg_reg <= {(in_pstrb[3] ? in_pwdata[31:24] : seg_reg[31:24]),
							(in_pstrb[2] ? in_pwdata[23:16] : seg_reg[23:16]),
							(in_pstrb[1] ? in_pwdata[15:8]  : seg_reg[15:8] ),
							(in_pstrb[0] ? in_pwdata[7:0]   : seg_reg[7:0]  )};
		end
	end
end

endmodule

module bcd7seg(
  input  [3:0] in,
  output [7:0] out
);
  reg [7:0] h;
  assign out = ~h;
  always @(*)begin
    case(in)
      4'b0000 : h = 8'b11111100;
      4'b0001 : h = 8'b01100000;
      4'b0010 : h = 8'b11011010;
      4'b0011 : h = 8'b11110010;
      4'b0100 : h = 8'b01100110;
      4'b0101 : h = 8'b10110110;
      4'b0110 : h = 8'b10111110;
      4'b0111 : h = 8'b11100000;
      4'b1000 : h = 8'b11111110;
      4'b1001 : h = 8'b11110110;
      4'b1010 : h = 8'b11101110;
      4'b1011 : h = 8'b00111110;
      4'b1100 : h = 8'b10011100;
      4'b1101 : h = 8'b01111010;
      4'b1110 : h = 8'b10011110;
      4'b1111 : h = 8'b10001110;

      // default null
      default : h = 8'b11111110;
    endcase
  end
endmodule
