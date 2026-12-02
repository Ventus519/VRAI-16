
`timescale 1ps/1ps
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
    INSTR_STREAM <= MEM_INSTR[INSTR_ADDR >> 2];
end

endmodule

//actual testbench
module VRAI_sync_tb ();
reg CLK;
reg nRESET;

wire SYS_nRESET;
wire UART_RX;
wire UART_TX;

wire [31:0] INSTR_STREAM;

always
#1 CLK = ~CLK;

wire [15:0] INSTR_ADDR;

SYNC_INSTR_MEM sync_instr_mem (
    .CLK(CLK),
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

RESET_STRETCH_SYNC #(2) reset_sync
(
    .CLK(CLK),
    .RAW_nRESET(nRESET),
    .SYS_nRESET(SYS_nRESET)
);

VRAI_SYNC_CORE vrai_sync_core (
    .CLK(CLK),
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
    
    .EX_HALT(HALT)
);

SYNC_INSTR_MEM instr_mem (
    .CLK(CLK),
    .INSTR_ADDR(INSTR_ADDR),
    .INSTR_STREAM(INSTR_STREAM)
);

wire [15:0] MAIN_MEM_RESULT;
MAIN_SYNC_MEM main_sync_mem (
    .CLK(CLK),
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
    .CLK(CLK),
    .SYS_nRESET(SYS_nRESET),
    .ADDR({1'b0, MEM_ADDR[14:0]}),
    .DATA_IN(MEM_STR_DATA),
    .STRH(DEVICES_STRH),
    .STRW(DEVICES_STRW),
    .LDH(DEVICES_LDH),
    .LDW(DEVICES_LDW),

    .DATA_OUT(DEVICES_MEM_RESULT),

    .UART_TX(UART_TX),
    .UART_RX(UART_RX)
);


wire [1:0] SIM_UART_STATUS;
wire [7:0] SIM_OUT;

reg [7:0] SIM_INPUT_STREAM [0:32767];
reg [15:0] SIM_INPUT_INDEX;

UART_TRANSMIT_8 #(868) uart_transmit_input
(
    .CLK(CLK),
    .UART_nRESET(SYS_nRESET),

    //VRAI processor interfacing
    .DATA_IN(SIM_INPUT_STREAM[SIM_INPUT_INDEX]), //transmitted
    .WRITE_REQ(1'b1),
    .WRITE_READY(SIM_UART_STATUS[0]),

    .UART_TX(UART_RX)
);


UART_RECEIVE_8 #(868) uart_receive_output
(
    .CLK(CLK),
    .UART_nRESET(SYS_nRESET),

    .READ_DATA_OUT(SIM_OUT), //received
    .CONSUME_READ(1'b1),
    .READ_READY(SIM_UART_STATUS[1]),

    //serial interfacing
    .UART_RX(UART_TX) //serial in
);

wire [15:0] MEM_RESULT;
assign MEM_RESULT = MAIN_MEM_RESULT | DEVICES_MEM_RESULT;
assign MEM_LD_DATA = MEM_RESULT;
integer tick = 0;
integer count = 0;

always @(posedge CLK) begin
    tick = tick + 1;
    if (tick > 100000000) begin
        $display("Time limit exceeded");
        $finish;
    end
    if (HALT) begin
        $display("PROGRAM SUCCESS");
        $finish;
    end
    if (SIM_UART_STATUS[0]) begin
        SIM_INPUT_INDEX <= SIM_INPUT_INDEX + 1;
    end

    if (count != 0) begin
        count = (count + 1)%6;
    end
    else if (DEVICES_STRW && (MEM_ADDR == 16'h8012)) begin
        count = 1;
        $display("STREAMING %x to OUT\n", MEM_STR_DATA);
    end
    else if (DEVICES_STRW && (MEM_ADDR == 16'h8042)) begin
        count = 1;
        $display("STREAMING %x to OUT\n", MEM_STR_DATA);
    end
    else if (DEVICES_LDW && (MEM_ADDR == 16'h8044)) begin
        count = 1;
        $display("READING %x from IN\n", MEM_LD_DATA);
    end
end

always @(posedge CLK, negedge SYS_nRESET) begin
    if (~SYS_nRESET) begin
        SIM_INPUT_INDEX <= 0;
    end
end


initial begin
    $dumpfile("build/VRAI_SYNC_TEST.vcd");
    $dumpvars(0, VRAI_sync_tb);
    $readmemh("memories/input.hex", SIM_INPUT_STREAM);
    CLK = 0;
    nRESET = 0;
    #1; 
    nRESET = 1;
end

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