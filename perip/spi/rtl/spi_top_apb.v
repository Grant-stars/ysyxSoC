// define this macro to enable fast behavior simulation
// for flash by skipping SPI transfers
//`define FAST_FLASH

module spi_top_apb #(
  parameter flash_addr_start = 32'h30000000,
  parameter flash_addr_end   = 32'h3fffffff,
  parameter spi_ss_num       = 8
) (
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

  output                  spi_sck,
  output [spi_ss_num-1:0] spi_ss,
  output                  spi_mosi,
  input                   spi_miso,
  output                  spi_irq_out
);

`ifdef FAST_FLASH

wire [31:0] data;
parameter invalid_cmd = 8'h0;
flash_cmd flash_cmd_i(
  .clock(clock),
  .valid(in_psel && !in_penable),
  .cmd(in_pwrite ? invalid_cmd : 8'h03),
  .addr({8'b0, in_paddr[23:2], 2'b0}),
  .data(data)
);
assign spi_sck    = 1'b0;
assign spi_ss     = 8'b0;
assign spi_mosi   = 1'b1;
assign spi_irq_out= 1'b0;
assign in_pslverr = 1'b0;
assign in_pready  = in_penable && in_psel && !in_pwrite;
assign in_prdata  = data[31:0];

`else

//如果是xip，则需要模仿in_xxx的行为，也即实现一个apb master
wire [31:0]  spi_paddr;
wire         spi_psel;
wire         spi_penable;
wire         spi_pwrite;
wire [31:0]  spi_pwdata;
wire  [3:0]  spi_pstrb;
wire         spi_pready;
wire [31:0]  spi_prdata;
wire         spi_pslverr;

wire xip;
reg [31:0] xip_paddr;
reg xip_penable;
reg xip_pwrite;
reg [31:0] xip_pwdata;
reg [31:0] xip_prdata;
reg [3:0] xip_pstrb;
wire xip_pready;


import "DPI-C" function void xip_write_flash();
always @(posedge clock) begin
	if((~(in_paddr <= 32'h10001fff)) && in_psel && (in_pwrite)) xip_write_flash();
end

assign xip = (~(in_paddr <= 32'h10001fff)) && in_psel && (!in_pwrite);
assign xip_pready = (xip_state==READY);

assign spi_paddr = xip ? xip_paddr : in_paddr;
assign spi_pwdata = xip ? xip_pwdata : in_pwdata;
assign spi_psel = (xip_state==READY) ? 0: in_psel;
assign spi_penable = xip ? xip_penable : in_penable;
assign spi_pstrb = xip ? xip_pstrb : in_pstrb;
assign spi_pwrite = xip ? xip_pwrite : in_pwrite;



assign in_pready = xip ? xip_pready : spi_pready;
assign in_prdata = xip ? xip_prdata : spi_prdata;
assign in_pslverr = xip ? 1'b0 : spi_pslverr;

reg [4:0] xip_state;
reg [4:0] xip_next_state;
parameter [4:0] IDLE = 0, CMD_SETUP = 1, CMD_ACCESS = 2, DIVIDER_IDLE = 3, DIVIDER_SETUP = 4, DIVIDER_ACCESS = 5,
				SS_IDLE = 6, SS_SETUP = 7, SS_ACCESS = 8, CTRL_IDLE = 9, CTRL_SETUP = 10, CTRL_ACCESS = 11,
				BUSY_IDLE = 12, BUSY_SETUP = 13, BUSY_ACCESS = 14, WAIT_IDLE = 15, WAIT_SETUP = 16, WAIT_ACCESS = 17,
				READ_IDLE = 18, READ_SETUP = 19, READ_ACCESS = 20,
				CLEAR_IDLE = 21, CLEAR_SETUP = 22, CLEAR_ACCESS = 23, READY = 24;


always @(*) begin
	case(xip_state)
		//cmd
		IDLE: begin
			if(xip) xip_next_state = CMD_SETUP;
			else xip_next_state = IDLE;
			xip_paddr = 32'h10001004;
			xip_pwdata = {8'b0, in_paddr[23:2], 2'b0} | 32'h03000000;
			xip_penable = 1'b0;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end
        
		CMD_SETUP: begin
			xip_next_state = CMD_ACCESS;
			xip_paddr = 32'h10001004;
			xip_pwdata = {8'b0, in_paddr[23:2], 2'b0} | 32'h03000000;
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		CMD_ACCESS: begin
			if(spi_pready) xip_next_state = DIVIDER_IDLE;
			else xip_next_state = CMD_ACCESS;
			xip_paddr = 32'h10001004;
			xip_pwdata = {8'b0, in_paddr[23:2], 2'b0} | 32'h03000000;
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end
	
		//divider
		DIVIDER_IDLE: begin
			xip_next_state = DIVIDER_SETUP;
			xip_paddr = 32'h10001014;
			xip_pwdata = 0;
			xip_penable = 1'b0;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		DIVIDER_SETUP: begin
			xip_next_state = DIVIDER_ACCESS;
			xip_paddr = 32'h10001014;
			xip_pwdata = 0;
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		DIVIDER_ACCESS: begin
			if(spi_pready) xip_next_state = SS_IDLE;
			else xip_next_state = DIVIDER_ACCESS;
			xip_paddr = 32'h10001014;
			xip_pwdata = 0;
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		//ss
		SS_IDLE: begin
			xip_next_state = SS_SETUP;
			xip_paddr = 32'h10001018;
			xip_pwdata = 32'd1;
			xip_penable = 1'b0;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		SS_SETUP: begin
			xip_next_state = SS_ACCESS;
			xip_paddr = 32'h10001018;
			xip_pwdata = 32'd1;
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		SS_ACCESS: begin
			if(spi_pready) xip_next_state = CTRL_IDLE;
			else xip_next_state = SS_ACCESS;
			xip_paddr = 32'h10001018;
			xip_pwdata = 32'd1;
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		//ctrl
		CTRL_IDLE: begin
			xip_next_state = CTRL_SETUP;
			xip_paddr = 32'h10001010;
			xip_pwdata = {18'b0, 1'b0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 7'h40};
			xip_penable = 1'b0;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		CTRL_SETUP: begin
			xip_next_state = CTRL_ACCESS;
			xip_paddr = 32'h10001010;
			xip_pwdata = {18'b0, 1'b0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 7'h40};
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		CTRL_ACCESS: begin
			if(spi_pready) xip_next_state = BUSY_IDLE;
			else xip_next_state = CTRL_ACCESS;
			xip_paddr = 32'h10001010;
			xip_pwdata = {18'b0, 1'b0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b0, 1'b0, 7'h40};
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		//busy
		BUSY_IDLE: begin
			xip_next_state = BUSY_SETUP;
			xip_paddr = 32'h10001010;
			xip_pwdata = {18'b0, 1'b0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b0, 7'h40};
			xip_penable = 1'b0;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		BUSY_SETUP: begin
			xip_next_state = BUSY_ACCESS;
			xip_paddr = 32'h10001010;
			xip_pwdata = {18'b0, 1'b0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b0, 7'h40};
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		BUSY_ACCESS: begin
			if(spi_pready) xip_next_state = WAIT_IDLE;
			else xip_next_state = BUSY_ACCESS;
			xip_paddr = 32'h10001010;
			xip_pwdata = {18'b0, 1'b0, 1'b0, 1'b0, 1'b1, 1'b0, 1'b1, 1'b0, 7'h40};
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		//wait
		WAIT_IDLE: begin
			xip_next_state = WAIT_SETUP;
			xip_paddr = 32'h10001010;
			xip_pwdata = 0;
			xip_penable = 1'b0;
			xip_pwrite = 1'b0;
			xip_pstrb = 0;
		end

		WAIT_SETUP: begin
			xip_next_state = WAIT_ACCESS;
			xip_paddr = 32'h10001010;
			xip_pwdata = 0;
			xip_penable = 1'b1;
			xip_pwrite = 1'b0;
			xip_pstrb = 0;
		end

		WAIT_ACCESS: begin
			if(spi_pready) begin
				if(spi_prdata[8])begin
					xip_next_state = WAIT_IDLE;
				end
				else xip_next_state = READ_IDLE;
			end
			else xip_next_state = WAIT_ACCESS;
			xip_paddr = 32'h10001010;
			xip_pwdata = 0;
			xip_penable = 1'b1;
			xip_pwrite = 1'b0;
			xip_pstrb = 0;
		end

		READ_IDLE: begin
			xip_next_state = READ_SETUP;
			xip_paddr = 32'h10001000;
			xip_pwdata = 0;
			xip_penable = 1'b0;
			xip_pwrite = 1'b0;
			xip_pstrb = 0;
		end

		READ_SETUP: begin
			xip_next_state = READ_ACCESS;
			xip_paddr = 32'h10001000;
			xip_pwdata = 0;
			xip_penable = 1'b1;
			xip_pwrite = 1'b0;
			xip_pstrb = 0;
		end

		READ_ACCESS: begin
			if(spi_pready) xip_next_state = CLEAR_IDLE;
			else xip_next_state = READ_ACCESS;
			xip_paddr = 32'h10001000;
			xip_pwdata = 0;
			xip_penable = 1'b1;
			xip_pwrite = 1'b0;
			xip_pstrb = 0;
		end

		CLEAR_IDLE: begin
			xip_next_state = CLEAR_SETUP;
			xip_paddr = 32'h10001018;
			xip_pwdata = 32'd0;
			xip_penable = 1'b0;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		CLEAR_SETUP: begin
			xip_next_state = CLEAR_ACCESS;
			xip_paddr = 32'h10001018;
			xip_pwdata = 32'd0;
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		CLEAR_ACCESS: begin
			if(spi_pready) xip_next_state = READY;
			else xip_next_state = CLEAR_ACCESS;
			xip_paddr = 32'h10001018;
			xip_pwdata = 32'd0;
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end

		READY: begin
			xip_next_state = IDLE;
			xip_paddr = 0;
			xip_pwdata = 32'd0;
			xip_penable = 1'b1;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b0;
		end

		default: begin
			xip_next_state = IDLE;
			xip_paddr = 32'h10001004;
			xip_pwdata = {8'b0, in_paddr[23:2], 2'b0} | 32'h03000000;
			xip_penable = 1'b0;
			xip_pwrite = 1'b1;
			xip_pstrb = 4'b1111;
		end
	endcase
end


always @(posedge clock) begin
	if(reset)begin
		xip_state <= 0;
	end
	else xip_state <= xip_next_state;
end

always @(posedge clock) begin
	if(reset) begin
		xip_prdata <= 0;
	end
	else if((xip_state==READ_ACCESS) && (spi_pready))
		xip_prdata <= {spi_prdata[7:0], spi_prdata[15:8], spi_prdata[23:16], spi_prdata[31:24]};
end

spi_top u0_spi_top (
  .wb_clk_i(clock),
  .wb_rst_i(reset),
  .wb_adr_i(spi_paddr[4:0]),
  .wb_dat_i(spi_pwdata),
  .wb_dat_o(spi_prdata),
  .wb_sel_i(spi_pstrb),
  .wb_we_i (spi_pwrite),
  .wb_stb_i(spi_psel),
  .wb_cyc_i(spi_penable),
  .wb_ack_o(spi_pready),
  .wb_err_o(spi_pslverr),
  .wb_int_o(spi_irq_out),

  .ss_pad_o(spi_ss),
  .sclk_pad_o(spi_sck),
  .mosi_pad_o(spi_mosi),
  .miso_pad_i(spi_miso)
);

`endif // FAST_FLASH

endmodule
