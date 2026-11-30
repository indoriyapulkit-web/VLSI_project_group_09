`default_nettype none
`include "rv16_defs.vh"
module muldiv(
    input wire clk,rst , valid_in,
    input wire [2:0] op ,
    input wire [15:0] a,b,
    input wire advance ,kill,
    output reg [15:0] result ,
    output wire md_stall
    );
    localparam S_IDLE = 2'd0,S_BUSY = 2'd1,S_DONE = 2'd2;
    reg [1:0] state;
    reg [2:0] op_reg;
    wire is_div;
    assign is_div=op[2];
    wire m_start,d_start;
    assign m_start=(state==S_IDLE)&&valid_in&&!is_div&&!kill&& !rst;
    assign d_start = (state==S_IDLE)&&valid_in&&is_div&&!kill&&!rst;
    wire m_busy,m_done;
    wire [31:0] prod;
    wire d_busy,d_done;
    wire [15:0] quo,rem;

    assign md_stall=valid_in&&(state!=S_DONE);

    mul16 u_mul (.clk(clk),.rst(rst),.start(m_start),.abort(kill),.a(a),.b(b),.a_signed((op == `MD_MULH) ||(op == `MD_MULHSU)),.b_signed  (op == `MD_MULH),.busy(m_busy),.done (m_done),.product(prod));

    div16 u_div (.clk(clk),.rst(rst),.start(d_start),.abort(kill),.dividend(a),.divisor(b),.is_signed((op == `MD_DIV) ||(op ==`MD_REM)),.busy(d_busy),.done(d_done),.quotient (quo),.remainder (rem));
    always @(posedge clk) begin
        if (rst) begin
            state<=S_IDLE;
            op_reg<=`MD_MUL;
            result<=16'd0;
        end
        else if (kill)
            state<=S_IDLE;
        else begin
            case (state)
                S_IDLE: begin
                    if (valid_in) begin
                        op_reg<=op;
                        state<=S_BUSY;
                    end
                end
                S_BUSY: begin
                    if ((!op_reg[2] && m_done && m_busy) ||( op_reg[2] && d_done && d_busy)) begin
                        case (op_reg)
                            `MD_MUL:
                                result<=prod[15:0];
                            `MD_MULH: 
                                result<=prod[31:16];
                            `MD_MULHSU:
                                result<=prod[31:16];

                            `MD_MULHU: 
                                result<=prod[31:16];
                            `MD_DIV:
                                result<=quo;  
                            `MD_DIVU:
                                result<=quo;
                            `MD_REM:
                                result<=rem;
                            `MD_REMU: 
                                result<=rem;                   
                            default:
                                result<=0;
                        endcase 
                        state<=S_DONE;
                    end
                end
                S_DONE:
                    if(advance) state<=S_IDLE;
                default:
                    state<=S_IDLE;
            endcase
        end
    end
endmodule
`default_nettype wire