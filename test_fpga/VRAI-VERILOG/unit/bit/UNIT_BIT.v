
module UNIT_BIT (
    input wire [15:0] A,
    input wire [15:0] B,

    input wire [15:0] IMM,

    input wire [3:0] CODE,
    
    output reg [15:0] RESULT
);

localparam [3:0] 
    AND = 4'h0,
    OR = 4'h1,
    NOR = 4'h2,
    XNOR = 4'h3,
    ROL = 4'h4,
    ROR = 4'h5,
    CTZ = 4'h6,
    CLZ = 4'h7,
    ANDI = 4'h8,
    ORI = 4'h9,
    NORI = 4'hA,
    XNORI = 4'hB,
    ROLI = 4'hC,
    RORI = 4'hD,
    POPCNT = 4'hE;


wire [4:0] CTZ_COUNT;
wire [4:0] CLZ_COUNT;
wire [4:0] POPCNT_COUNT;

CTZ_16 ctz_unit (
    .A(A),
    .COUNT(CTZ_COUNT)
);

CLZ_16 clz_unit (
    .A(A),
    .COUNT(CLZ_COUNT)
);

POPCNT_16 popcnt_unit (
    .A(A),
    .COUNT(POPCNT_COUNT)
);

always @(*) begin
    RESULT = 16'h0000;
    case (CODE)
        AND: RESULT = A & B;
        OR: RESULT = A | B;
        NOR: RESULT = ~(A | B);
        XNOR: RESULT = ~(A ^ B);
        ROL: RESULT = (A << B[3:0]) | (A >> (16 - B[3:0]));
        ROR: RESULT = (A >> B[3:0]) | (A << (16 - B[3:0]));
        CTZ: RESULT[4:0] = CTZ_COUNT;
        CLZ: RESULT[4:0] = CLZ_COUNT;
        ANDI: RESULT = A & IMM;
        ORI: RESULT = A | IMM;
        NORI: RESULT = ~(A | IMM);
        XNORI: RESULT = ~(A ^ IMM);
        ROLI: RESULT = (A << IMM[3:0]) | (A >> (16 - IMM[3:0]));
        RORI: RESULT = (A >> IMM[3:0]) | (A << (16 - IMM[3:0]));
        POPCNT: RESULT[4:0] = POPCNT_COUNT;
        default: RESULT = 16'h0000; //DEFAULT TO ZERO FOR UNRECOGNIZED CODES
    endcase

end


`ifdef FORMAL

    reg [4:0] POPCNT_TEST_FORMAL = 5'h00;
    reg [4:0] CLZ_COUNT_FORMAL = 5'h00;
    reg [4:0] CTZ_COUNT_FORMAL = 5'h00;

    reg CLZ_END = 0;
    reg CTZ_END = 0;
    always @(*) begin
        POPCNT_TEST_FORMAL = 5'h00;
        CLZ_COUNT_FORMAL = 5'h10;
        CTZ_COUNT_FORMAL = 5'h10;
        CLZ_END = 0;
        CTZ_END = 0;

        if (CODE == 4'hF) begin //this is an invalid code
            assert(RESULT == 16'h0000);
        end

        for (int i = 0; i < 16; i = i + 1) begin
            if (~CTZ_END & A[i]) begin
                CTZ_COUNT_FORMAL = i;
                CTZ_END = 1'b1;
            end
            if (~CLZ_END & A[15-i]) begin
                CLZ_COUNT_FORMAL = i;
                CLZ_END = 1'b1;
            end

            POPCNT_TEST_FORMAL = POPCNT_TEST_FORMAL + {4'h0, A[i]};
        end
        
        assert(POPCNT_TEST_FORMAL == POPCNT_COUNT);
        assert(CTZ_COUNT_FORMAL == CTZ_COUNT);
        assert(CLZ_COUNT_FORMAL == CLZ_COUNT);
    end



`endif

endmodule
