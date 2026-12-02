module UART_RECEIVE_8 #(parameter CLKS_PER_BIT = 868)
(
    input wire CLK,
    input wire UART_nRESET,

    output wire [7:0] READ_DATA_OUT, //received
    input wire CONSUME_READ,
    output wire READ_READY,

    //serial interfacing
    input wire UART_RX //serial in
);
localparam IDLE = 2'b00,
           START = 2'b01,
           DATA = 2'b10,
           STOP = 2'b11;


reg [1:0] READ_STATE;
reg [15:0] READ_CLK_COUNT;
reg [2:0] READ_BIT_INDEX;
reg [7:0] READ_SHIFT_REG;

reg UART_READ_READY;
reg [7:0] HELD_DATA;

assign READ_READY = UART_READ_READY;
assign READ_DATA_OUT = HELD_DATA;

reg rx_sync0, rx_sync1;


always @(posedge CLK, negedge UART_nRESET) begin
    if (~UART_nRESET) begin
        rx_sync0 <= 1'b1; //initialize read idle
        rx_sync1 <= 1'b1; //initialize read idle
    end else begin
        rx_sync0 <= UART_RX;
        rx_sync1 <= rx_sync0;
    end
end

always @(posedge CLK, negedge UART_nRESET) begin
    if (~UART_nRESET) begin
        UART_READ_READY <= 1'b0;
        HELD_DATA <= 8'h00;

        READ_STATE <= IDLE;
        READ_CLK_COUNT <= 16'h0000;
        READ_BIT_INDEX <= 3'h0;
        READ_SHIFT_REG <= 8'h00;

    end else begin
       

        //receieve
        case (READ_STATE)
            IDLE: begin
                READ_CLK_COUNT <= 16'h0000;
                READ_BIT_INDEX <= 3'h0;
                if (rx_sync1 == 1'b0) begin
                    READ_STATE <= START;
                end
            end

            START: begin
                //read from midpoint of the received signal
                if (READ_CLK_COUNT == (CLKS_PER_BIT - 1) / 2) begin
                    //check if the start bit is still asserted
                    if (rx_sync1 == 1'b0) begin
                        READ_CLK_COUNT <= 16'h0000;
                        READ_STATE <= DATA;
                    end else begin
                        READ_STATE <= IDLE; //found a glitch in the START BIT, return to idle
                    end
                end else begin
                    READ_CLK_COUNT <= READ_CLK_COUNT + 1;
                end
            end

            DATA: begin
                if (READ_CLK_COUNT < (CLKS_PER_BIT - 1)) begin
                    READ_CLK_COUNT <= READ_CLK_COUNT + 1;
                end else begin
                    READ_CLK_COUNT <= 16'h0000;
                    READ_SHIFT_REG[READ_BIT_INDEX] <= rx_sync1;
                    if (READ_BIT_INDEX < 3'h7) begin
                        READ_BIT_INDEX <= READ_BIT_INDEX + 1;
                    end else begin
                        READ_BIT_INDEX <= 3'h0;
                        READ_STATE <= STOP;
                    end
                end
            end
            
            STOP: begin
                //this is where errors would be found... once the processor interface recognizes them
                if (READ_CLK_COUNT < CLKS_PER_BIT - 1) begin
                    READ_CLK_COUNT <= READ_CLK_COUNT + 1;
                end else begin
                    READ_CLK_COUNT <= 16'h0000;
                    HELD_DATA <= READ_SHIFT_REG;
                    READ_STATE <= IDLE;
                    UART_READ_READY <= 1'b1;
                end
            end 
        endcase

        //acknowledge read
        if (CONSUME_READ && READ_READY) begin
            UART_READ_READY <= 1'b0;
        end

    end
end



endmodule