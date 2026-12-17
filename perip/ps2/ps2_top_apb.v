module ps2_top_apb(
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

  input         ps2_clk,
  input         ps2_data
);


reg new_req;
always @(posedge clock) begin
	if(reset) new_req <= 0;
	else new_req <= in_psel & (!in_penable);
end

wire read_code = ~(in_paddr[0] | in_pwrite);


assign in_pready = 1'b1;
assign in_pslverr = overflow;
assign in_prdata = (read_code & ps2_keyboard_ready) ? {24'b0, code_data} : 32'b0;


wire ps2_keyboard_ready, ps2_keyboard_nextdata_n, overflow;
wire [7:0] code_data;

assign ps2_keyboard_nextdata_n = !new_req;

ps2_keyboard ps2_keyboard(
	.clk(clock),
	.clrn(~reset),
	.ps2_clk(ps2_clk),
	.ps2_data(ps2_data),
	.data(code_data),
	.ready(ps2_keyboard_ready),
	.nextdata_n(ps2_keyboard_nextdata_n),
	.overflow(overflow)
);

endmodule


module ps2_keyboard(clk,clrn,ps2_clk,ps2_data,data,
                    ready,nextdata_n,overflow);
    input clk,clrn,ps2_clk,ps2_data;
    input nextdata_n;
    output [7:0] data;
    output reg ready;
    output reg overflow;     // fifo overflow
    // internal signal, for test
    reg [9:0] buffer;        // ps2_data bits
    reg [7:0] fifo[255:0];     // data fifo
    reg [7:0] w_ptr,r_ptr;   // fifo write and read pointers
    reg [3:0] count;  // count ps2_data bits
    // detect falling edge of ps2_clk
    reg [2:0] ps2_clk_sync;
    //同步时钟域
    always@(posedge clk)begin
        ps2_clk_sync <= {ps2_clk_sync[1:0],ps2_clk};
    end

    //下降沿触发采样
    wire sampling;
    assign  sampling = (ps2_clk_sync[2] & (~ps2_clk_sync[1]));
    
    assign data = fifo[r_ptr];

    //采样读取
    always@(posedge clk)begin
        if(!clrn)begin
            ready<=0; overflow<=0; buffer<=0; w_ptr<=0; r_ptr<=0; count<=0;
        end
        else begin
            if(ready)begin
                if(!nextdata_n)begin
                    r_ptr<=r_ptr+8'b1;
                    if(w_ptr==(r_ptr+8'b1))begin
                        ready<=1'b0;
                    end
                end
            end
            if(sampling)begin
                if(count==4'd10)begin
                    if((~buffer[0]) && ((^buffer[9:1])) && ps2_data) begin
                        fifo[w_ptr]<=buffer[8:1];
                        w_ptr<=w_ptr+8'b1;
                        overflow <= overflow | (r_ptr==w_ptr+8'b1);
                        ready<=1'b1;
                    end
                    count<=4'b0;
                end
                else begin
                    count<=count+4'b1;
                    buffer[count]<=ps2_data;
                end
            end
        end
    end
endmodule


