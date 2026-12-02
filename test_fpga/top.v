module top_vrai
(
    input wire CLK,
    input wire nRESET,
    input wire UART_RX,
    output wire UART_TX,

    //output wire RESET_ACTIVE,
    output wire [7:0] UART_READ_OUT,
    output wire [7:0] UART_WRITE_OUT,
);


wire [15:0] TEST_REG_IO;

assign UART_READ_OUT = UART_READ_DATA_OUT[15:8];
assign UART_WRITE_OUT = UART_WRITE_DATA_OUT[7:0];


wire [7:0] UART_STATUS_OUT;
//assign UART_WRITE_OUT = UART_STATUS_OUT;

wire [7:0] UART_WRITE_DATA_OUT;
wire [7:0] UART_READ_DATA_OUT;

wire CLK_50M;
wire CLK_50M_UNBUF;
wire PLL_CLKFB;
wire PLL_LOCKED;

PLLE2_BASE #(
    .CLKIN1_PERIOD(10.0),   // 100 MHz input (10 ns period)
    .CLKFBOUT_MULT(8),      // VCO = 100 MHz * 8 = 800 MHz
    .DIVCLK_DIVIDE(1),
    .CLKOUT0_DIVIDE(64),    // 800 MHz / 16 = 50 MHz
    .CLKOUT0_DUTY_CYCLE(0.5),
    .CLKOUT0_PHASE(0.0)
) pll_50m_inst (
    .CLKIN1(CLK),
    .CLKFBIN(PLL_CLKFB),
    .CLKFBOUT(PLL_CLKFB),
    .CLKOUT0(CLK_50M_UNBUF),
    .LOCKED(PLL_LOCKED),
    .PWRDWN(1'b0),
    .RST(~nRESET)           // PLLE2_BASE expects an active-high reset
);

BUFG bufg_50m_inst (
    .I(CLK_50M_UNBUF),
    .O(CLK_50M)
);


wire [15:0] INSTR_ADDR;
wire [31:0] INSTR_STREAM;

//assign RESET_ACTIVE = ~nRESET;

SYNC_INSTR_MEM sync_instr_mem (
    .CLK(CLK_50M),
    .INSTR_ADDR(INSTR_ADDR),
    .INSTR_STREAM(INSTR_STREAM)
);

wire MAIN_STRH;
wire MAIN_STRW;
wire MAIN_LDH;
wire MAIN_LDW;

wire DEVICES_STRH;
wire DEVICES_STRW;
wire DEVICES_LDH;
wire DEVICES_LDW;

wire INVALID_MEM;

wire [15:0] MEM_STR_DATA;
wire [15:0] MEM_ADDR;
wire [15:0] MEM_LD_DATA;

wire HALT;

wire SYS_nRESET;

RESET_STRETCH_SYNC #(16) reset_sync
(
    .CLK(CLK_50M),
    .RAW_nRESET(nRESET & PLL_LOCKED),
    .SYS_nRESET(SYS_nRESET)
);

VRAI_SYNC_CORE vrai_sync_core (
    .CLK(CLK_50M),
    .nRESET(SYS_nRESET),
    
    .INSTR_STREAM(INSTR_STREAM),
    .INSTR_ADDR(INSTR_ADDR),
    
    .MAIN_STRH(MAIN_STRH),
    .MAIN_STRW(MAIN_STRW),
    .MAIN_LDH(MAIN_LDH),
    .MAIN_LDW(MAIN_LDW),

    .DEVICES_STRH(DEVICES_STRH),
    .DEVICES_STRW(DEVICES_STRW),
    .DEVICES_LDH(DEVICES_LDH),
    .DEVICES_LDW(DEVICES_LDW),

    .MEM_STR_DATA(MEM_STR_DATA),
    .MEM_ADDR(MEM_ADDR),
    .MEM_LD_DATA(MEM_LD_DATA),
    
    .EX_HALT(HALT),
    .TEST_REG(TEST_REG_IO)
);

wire [15:0] MAIN_MEM_RESULT;
MAIN_SYNC_MEM main_sync_mem (
    .CLK(CLK_50M),
    .ADDR({1'b0, MEM_ADDR[14:0]}),
    .DATA_IN(MEM_STR_DATA),
    .STRH(MAIN_STRH),
    .STRW(MAIN_STRW),
    .LDH(MAIN_LDH),
    .LDW(MAIN_LDW),

    .DATA_OUT(MAIN_MEM_RESULT)
);


wire [15:0] DEVICES_MEM_RESULT;
DEVICE_SYNC_MEM device_sync_mem (
    .CLK(CLK_50M),
    .SYS_nRESET(SYS_nRESET),
    .ADDR({1'b0, MEM_ADDR[14:0]}),
    .DATA_IN(MEM_STR_DATA),
    .STRH(DEVICES_STRH),
    .STRW(DEVICES_STRW),
    .LDH(DEVICES_LDH),
    .LDW(DEVICES_LDW),

    .DATA_OUT(DEVICES_MEM_RESULT),

    .UART_TX(UART_TX),
    .UART_RX(UART_RX),
    .UART_READ_DATA_OUT(UART_READ_DATA_OUT),
    .UART_WRITE_DATA_OUT(UART_WRITE_DATA_OUT),
    .UART_STATUS_OUT(UART_STATUS_OUT)
);


wire [15:0] MEM_RESULT;
assign MEM_RESULT = MAIN_MEM_RESULT | DEVICES_MEM_RESULT;
assign MEM_LD_DATA = MEM_RESULT;



endmodule


module RESET_STRETCH_SYNC #(parameter HOLD_CYCLES = 2) 
(
    input wire CLK,
    input wire RAW_nRESET,

    output wire SYS_nRESET
);

localparam COUNT_WIDTH = $clog2(HOLD_CYCLES + 1);

reg nRESET_FF_0;
reg nRESET_FF_1;

reg [COUNT_WIDTH-1:0] CYCLE_COUNT;
reg nRESET_OUT;

assign SYS_nRESET = nRESET_OUT;

always @(posedge CLK, negedge RAW_nRESET) begin
    if (~RAW_nRESET) begin
        nRESET_FF_0 <= 1'b0;
        nRESET_FF_1 <= 1'b0;
    end else begin
        nRESET_FF_0 <= 1'b1;
        nRESET_FF_1 <= nRESET_FF_0;
    end
end

always @(posedge CLK, negedge nRESET_FF_1) begin
    if (~nRESET_FF_1) begin
        CYCLE_COUNT <= {COUNT_WIDTH{1'b0}};
        nRESET_OUT <= 1'b0;
    end else begin
        if (CYCLE_COUNT < HOLD_CYCLES) begin
            CYCLE_COUNT <= CYCLE_COUNT + 1;
            nRESET_OUT <= 1'b0;
        end else begin
            nRESET_OUT <= 1'b1;
        end
    end
end


endmodule

module SYNC_INSTR_MEM (
  input wire CLK,

  input wire [15:0] INSTR_ADDR,

  output reg [31:0] INSTR_STREAM  
);

reg [31:0] MEM_INSTR [0:16383];

initial begin
    $readmemh("program_alpha.hex", MEM_INSTR);
end

always @(posedge CLK) begin
    INSTR_STREAM <= MEM_INSTR[INSTR_ADDR[15:2]];
end

endmodule