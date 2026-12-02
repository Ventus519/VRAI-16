//BOARD f: 100 MHz
/*
    for a baud rate of 115200 (115.2 kHz)
    use CLKS_PER_BIT = 100 MHz / 115.2 KHz = 868 (assuming CLK is 100 MHz, round to nearest int)

    

*/

module UART_TRANSMIT_8 #(parameter CLKS_PER_BIT = 868) 
(
    input wire CLK,
    input wire UART_nRESET,

    //VRAI processor interfacing
    input wire [7:0] DATA_IN, //transmitted
    input wire WRITE_REQ,
    output wire WRITE_READY,

    output reg UART_TX //serial out
);

localparam IDLE = 2'b00,
           START = 2'b01,
           DATA = 2'b10,
           STOP = 2'b11;

reg UART_WRITE_READY;
assign WRITE_READY = UART_WRITE_READY;

reg [1:0] TRANSMIT_STATE;
reg [15:0] TRANSMIT_CLK_COUNT;
reg [2:0] TRANSMIT_BIT_INDEX;
reg [7:0] TRANSMIT_SHIFT_REG;


always @(posedge CLK, negedge UART_nRESET) begin
    if (~UART_nRESET) begin
        UART_WRITE_READY <= 1'b1;
        UART_TX <= 1'b1; //UART IDLE OUTPUT

        TRANSMIT_STATE <= IDLE;
        TRANSMIT_CLK_COUNT <= 16'h0000;
        TRANSMIT_BIT_INDEX <= 3'h0;
        TRANSMIT_SHIFT_REG <= 8'h00;

    end else begin
        //transmit
        case (TRANSMIT_STATE)
            IDLE: begin //output 1
                UART_TX <= 1'b1;
                //if write requested
                if (WRITE_REQ && WRITE_READY) begin
                    TRANSMIT_SHIFT_REG <= DATA_IN;
                    UART_WRITE_READY <= 1'b0;
                    TRANSMIT_STATE <= START;
                end else begin
                    UART_WRITE_READY <= 1'b1;
                end
            end

            START: begin //output 0
                UART_TX <= 1'b0;
                //hold for CLKS per bit cycles (for synchronizing with baud rate)
                if (TRANSMIT_CLK_COUNT < (CLKS_PER_BIT - 1)) begin
                    TRANSMIT_CLK_COUNT <= TRANSMIT_CLK_COUNT + 1;
                end else begin
                    TRANSMIT_STATE <= DATA;
                    TRANSMIT_CLK_COUNT <= 16'h0000;
                end

            end

            DATA: begin
                UART_TX <= TRANSMIT_SHIFT_REG[TRANSMIT_BIT_INDEX];
                if (TRANSMIT_CLK_COUNT < (CLKS_PER_BIT - 1)) begin
                    TRANSMIT_CLK_COUNT <= TRANSMIT_CLK_COUNT + 1;
                end else begin
                    TRANSMIT_CLK_COUNT <= 16'h0000;
                    if (TRANSMIT_BIT_INDEX < 3'h7) begin
                        TRANSMIT_BIT_INDEX <= TRANSMIT_BIT_INDEX + 1;
                    end else begin
                        TRANSMIT_BIT_INDEX <= 3'h0;
                        TRANSMIT_STATE <= STOP;
                    end
                end

            end

            STOP: begin
                UART_TX <= 1'b1; //stop bit
                if (TRANSMIT_CLK_COUNT < (CLKS_PER_BIT - 1)) begin
                    TRANSMIT_CLK_COUNT <= TRANSMIT_CLK_COUNT + 1;
                end else begin
                    TRANSMIT_STATE <= IDLE;
                    TRANSMIT_CLK_COUNT <= 16'h0000;
                    UART_WRITE_READY <= 1'b1;
                end

            end            
        endcase
    end
end


endmodule