module ADDR_CALC (
    input wire [15:0] BASE_ADDR,
    input wire [15:0] OFFSET,

    output wire MEM_MAIN,
    output wire MEM_DEVICES,

    output wire [15:0] RESULT_ADDR
);

assign RESULT_ADDR = BASE_ADDR + OFFSET;
assign MEM_MAIN = (RESULT_ADDR < 16'h8000) ? 1'b1 : 1'b0;
assign MEM_DEVICES = (RESULT_ADDR >= 16'h8000) ? 1'b1 : 1'b0;


endmodule


module MAIN_SYNC_MEM (
    input wire CLK,

    input wire [15:0] ADDR,
    input wire [15:0] DATA_IN,
    input wire STRH,
    input wire STRW,
    input wire LDH,
    input wire LDW,

    output reg [15:0] DATA_OUT
);

reg [7:0] MEM_EVEN [0:16383];
reg [7:0] MEM_ODD  [0:16383];

wire ADDR_ODD_ALIGN;
wire [13:0] ADDR_BASE;

assign ADDR_BASE = ADDR[14:1];
assign ADDR_ODD_ALIGN = ADDR[0];

wire [13:0] ADDR_ODD;
wire [13:0] ADDR_EVEN;

assign ADDR_ODD = ADDR_BASE;
assign ADDR_EVEN = ADDR_ODD_ALIGN? (ADDR_BASE + 1) : ADDR_BASE;

wire [1:0] OP;

assign OP[0] = LDH;
assign OP[1] = (ADDR < 16'h7FFF)? LDW: 1'b0;


wire WRITE_ODD_H;
wire WRITE_EVEN_H;
wire WRITE_ODD_W;
wire WRITE_EVEN_W;

assign WRITE_ODD_H = STRH & ADDR_ODD_ALIGN;
assign WRITE_EVEN_H = STRH & ~ADDR_ODD_ALIGN;

assign WRITE_ODD_W = (ADDR < 16'h7FFF)? STRW : 1'b0;
assign WRITE_EVEN_W = (ADDR < 16'h7FFF)? STRW : 1'b0;

wire WRITE_ODD;
wire WRITE_EVEN;

assign WRITE_ODD = WRITE_ODD_H | WRITE_ODD_W;
assign WRITE_EVEN = WRITE_EVEN_H | WRITE_EVEN_W;

wire [7:0] DATA_ODD_H;
wire [7:0] DATA_ODD_W;

wire [7:0] DATA_EVEN_H;
wire [7:0] DATA_EVEN_W;

wire [7:0] DATA_ODD;
wire [7:0] DATA_EVEN;

assign DATA_ODD_H = WRITE_ODD_H? DATA_IN[7:0]: 8'h00;
assign DATA_EVEN_H = WRITE_EVEN_H? DATA_IN[7:0]: 8'h00;

assign DATA_ODD_W = WRITE_ODD_W? DATA_IN[7:0]: 8'h00;
assign DATA_EVEN_W = WRITE_EVEN_W? DATA_IN[15:8]: 8'h00;

assign DATA_ODD = DATA_ODD_H | DATA_ODD_W;
assign DATA_EVEN = DATA_EVEN_H | DATA_EVEN_W;

reg [7:0] DATA_OUT_EVEN;
reg [7:0] DATA_OUT_ODD;

reg ADDR_ODD_ALIGN_DELAY;

reg [1:0] OP_DELAY;

always @(posedge CLK) begin
    OP_DELAY <= OP;
    ADDR_ODD_ALIGN_DELAY <= ADDR_ODD_ALIGN;
    DATA_OUT_ODD <= MEM_ODD[ADDR_ODD];
    DATA_OUT_EVEN <= MEM_EVEN[ADDR_EVEN];

    if (WRITE_ODD) begin
        MEM_ODD[ADDR_ODD] <= DATA_ODD;
    end
    if (WRITE_EVEN) begin
        MEM_EVEN[ADDR_EVEN] <= DATA_EVEN;
    end
end

always @(*) begin
    DATA_OUT = 16'h0000;
    case (OP_DELAY)
        2'b01: begin 
            DATA_OUT = {8'h00, ADDR_ODD_ALIGN_DELAY? DATA_OUT_ODD : DATA_OUT_EVEN};
        end
        2'b10: begin
            DATA_OUT = ADDR_ODD_ALIGN_DELAY? {DATA_OUT_ODD, DATA_OUT_EVEN} : {DATA_OUT_EVEN, DATA_OUT_ODD};
        end 
    endcase
end



/*
reg [7:0] MEM [0:32767];

initial begin
    $readmemh("memories/mem_init.hex", MEM);
end

always @(posedge CLK) begin
    if (STRH) begin
        MEM[ADDR] <= DATA_IN[7:0];
        DATA_OUT <= 16'h0000;
    end
    else if (STRW && (ADDR < 16'h7FFF)) begin
        MEM[ADDR] <= DATA_IN[15:8];
        MEM[ADDR+1] <= DATA_IN[7:0];
        DATA_OUT <= 16'h0000;
    end
    else if (LDH) begin
        DATA_OUT <= {8'h00, MEM[ADDR]};
    end
    else if (LDW && (ADDR < 16'h7FFF)) begin
        DATA_OUT <= {MEM[ADDR], MEM[ADDR+1]};
    end
end
*/

endmodule


module DEVICE_SYNC_MEM (
    input wire CLK,
    input wire SYS_nRESET,

    input wire [15:0] ADDR,
    input wire [15:0] DATA_IN,
    input wire STRH,
    input wire STRW,
    input wire LDH,
    input wire LDW,

    output reg [15:0] DATA_OUT,

    input wire UART_RX,
    output wire UART_TX,

    //debug
    output wire [7:0] UART_READ_DATA_OUT,
    output wire [7:0] UART_WRITE_DATA_OUT,
    output wire [7:0] UART_STATUS_OUT
);
/*
    EXT::UART - 0x8040 ~ 0x804F
*/

//CTRL REGIONS
localparam UART_CTRL_ADDR = 16'h0040;

//STATUS REGIONS
localparam UART_STATUS_ADDR = 16'h0041;

//INPUT DATA REGIONS
localparam UART_READ_DATA_ADDR = 16'h0044;

//OUTPUT DATA REGIONS
localparam UART_WRITE_DATA_ADDR = 16'h0042;

reg [7:0] UART_CTRL_REG;
reg [7:0] UART_STATUS_REG;

reg [15:0] UART_WRITE_DATA_REG;
reg [15:0] UART_READ_DATA_REG;

assign UART_WRITE_DATA_OUT = UART_WRITE_DATA_REG[7:0];

wire [7:0] UART_STATUS;

UART_8 #(434) uart_test (
    .CLK(CLK),
    .UART_nRESET(SYS_nRESET),

    .DATA_IN(UART_WRITE_DATA_REG[7:0]),
    .READ_DATA_OUT(UART_READ_DATA_OUT),

    .CTRL(UART_CTRL_REG),
    .STATUS(UART_STATUS),

    .UART_RX(UART_RX),
    .UART_TX(UART_TX)
);


assign UART_STATUS_OUT = UART_STATUS;

always @(posedge CLK) begin
    if (~SYS_nRESET) begin
        //UART_STATUS_REG <= 8'h00;
        UART_READ_DATA_REG <= 16'h0000;
        //UART_CTRL_REG <= 8'h00;
        UART_WRITE_DATA_REG <= 16'h0000;
    end
    if (SYS_nRESET) begin
        UART_STATUS_REG <= UART_STATUS;
        UART_READ_DATA_REG <= {8'h00, UART_READ_DATA_OUT};
        if (STRH) begin
            DATA_OUT <= 16'h0000;
            if (ADDR == UART_CTRL_ADDR) begin
                UART_CTRL_REG <= DATA_IN[7:0];
            end
            else if (ADDR == UART_WRITE_DATA_ADDR) begin
                UART_WRITE_DATA_REG <= {DATA_IN[7:0], 8'h00};
            end
            else if (ADDR == UART_WRITE_DATA_ADDR+1) begin
                UART_WRITE_DATA_REG <= {8'h00, DATA_IN[7:0]};
            end
        end
        else if (STRW) begin
            DATA_OUT <= 16'h0000;
            if (ADDR == UART_WRITE_DATA_ADDR) begin
                UART_WRITE_DATA_REG <= DATA_IN;
            end
        end
        else if (LDH) begin
            if (ADDR == UART_CTRL_ADDR) begin
                DATA_OUT <= {8'h00, UART_CTRL_REG};
            end
            else if (ADDR == UART_STATUS_ADDR) begin
                DATA_OUT <= {8'h00, UART_STATUS_REG};
            end
            else if (ADDR == UART_READ_DATA_ADDR) begin
                DATA_OUT <= {UART_READ_DATA_REG[15:8], 8'h00};
            end
            else if (ADDR == UART_READ_DATA_ADDR+1) begin
                DATA_OUT <= {8'h00, UART_READ_DATA_REG[7:0]};
            end
            else begin
                DATA_OUT <= 16'h0000;
            end
        end
        else if (LDW) begin
            if (ADDR == UART_READ_DATA_ADDR) begin
               DATA_OUT <= UART_READ_DATA_REG; 
            end
            else begin
                DATA_OUT <= 16'h0000;
            end
        end else begin
            DATA_OUT <= 16'h0000;
        end
    end
end

/*
reg [7:0] MEM [0:32767];


wire [7:0] UART_STATUS;
//wire [7:0] UART_READ_DATA_OUT;

assign UART_STATUS_OUT = UART_STATUS;
assign UART_WRITE_DATA_OUT = UART_STORED_WRITE_DATA[7:0];

wire [7:0] UART_STORED_STATUS;
wire [15:0] UART_STORED_READ_DATA;
wire [15:0] UART_STORED_WRITE_DATA;

assign UART_STORED_STATUS = MEM[UART_STATUS_ADDR];
assign UART_STORED_READ_DATA = {MEM[UART_READ_DATA_ADDR], MEM[UART_READ_DATA_ADDR+1]};
assign UART_STORED_WRITE_DATA = {MEM[UART_WRITE_DATA_ADDR], MEM[UART_WRITE_DATA_ADDR+1]};

UART_8 #(434) uart_test (
    .CLK(CLK),
    .UART_nRESET(SYS_nRESET),

    .DATA_IN(UART_STORED_WRITE_DATA[7:0]),
    .READ_DATA_OUT(UART_READ_DATA_OUT),

    .CTRL(MEM[UART_CTRL_ADDR]),
    .STATUS(UART_STATUS),

    .UART_RX(UART_RX),
    .UART_TX(UART_TX)
);

always @(posedge CLK) begin
    
    MEM[UART_STATUS_ADDR] <= UART_STATUS;
    MEM[UART_READ_DATA_ADDR] <= 8'h00;
    MEM[UART_WRITE_DATA_ADDR] <= 8'h00;
    MEM[UART_READ_DATA_ADDR+1] <= UART_READ_DATA_OUT;

    if (STRH) begin
        DATA_OUT <= 16'h0000;
        MEM[ADDR] <= DATA_IN[7:0];
    end 
    else if (STRW && (ADDR < 16'h7FFF)) begin
        DATA_OUT <= 16'h0000;
        MEM[ADDR] <= DATA_IN[15:8];
        MEM[ADDR+1] <= DATA_IN[7:0];
    end
    else if (LDH) begin
        DATA_OUT <= MEM[ADDR];
    end
    else if (LDW && (ADDR < 16'h7FFF)) begin
        DATA_OUT <= {MEM[ADDR], MEM[ADDR+1]};
    end

end
*/


endmodule





module UNIT_MEM (
    input wire [15:0] BASE_ADDR,
    input wire [15:0] OFFSET,

    input wire [15:0] VALUE_IN,
    
    input wire [3:0] CODE,

    output wire [15:0] DEST_ADDR,
    output wire [15:0] VALUE_FOUND,
    
    output wire MEM_MAIN_STRH,
    output wire MEM_MAIN_STRW,
    output wire MEM_MAIN_LDH,
    output wire MEM_MAIN_LDW,

    output wire MEM_DEVICES_STRH,
    output wire MEM_DEVICES_STRW,
    output wire MEM_DEVICES_LDH,
    output wire MEM_DEVICES_LDW,

    output wire MEM_INVALID
);

wire MEM_MAIN;
wire MEM_DEVICES;
wire [15:0] DEST;

ADDR_CALC addr(
    .BASE_ADDR(BASE_ADDR),
    .OFFSET(OFFSET),
    .RESULT_ADDR(DEST),
    .MEM_MAIN(MEM_MAIN),
    .MEM_DEVICES(MEM_DEVICES)
);

assign DEST_ADDR = DEST;

localparam STR_H = 4'h9,
           STR_W = 4'hA,
           LD_H = 4'h1,
           LD_W = 4'h2;


reg STRH;
reg STRW;
reg LDH;
reg LDW;
reg INVALID;

always @(*) begin
    STRH = 0;
    STRW = 0;
    LDH = 0;
    LDW = 0;
    INVALID = 0;
    case (CODE)
        STR_H: STRH = 1;
        STR_W: STRW = 1;
        LD_H: LDH = 1;
        LD_W: LDW = 1;
        default: INVALID = 1;
    endcase
end

assign MEM_MAIN_STRH = MEM_MAIN & STRH;
assign MEM_MAIN_STRW = MEM_MAIN & STRW;
assign MEM_MAIN_LDH = MEM_MAIN & LDH;
assign MEM_MAIN_LDW = MEM_MAIN & LDW;

assign MEM_DEVICES_STRH = MEM_DEVICES & STRH;
assign MEM_DEVICES_STRW = MEM_DEVICES & STRW;
assign MEM_DEVICES_LDH = MEM_DEVICES & LDH;
assign MEM_DEVICES_LDW = MEM_DEVICES & LDW;

assign MEM_INVALID = INVALID;

assign VALUE_FOUND = VALUE_IN;

endmodule
