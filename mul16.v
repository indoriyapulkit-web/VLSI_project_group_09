`default_nettype none
`include "rv16_defs.vh"
module mul16 #(parameter IMPL="ITER")(
    input wire clk,rst, start,abort,
    input wire [15:0] a,b,
    input wire a_signed, b_signed,
    output reg  busy, done,
    output reg [31:0] product
    );
    reg neg_reg;
    reg [4:0]cycle_counter;
    wire a_neg,b_neg;
    wire [15:0] a_mag,b_mag;
    reg [31:0] multiplicand;
    reg [15:0] multiplier;
    
    assign a_neg=a_signed&a[15];
    assign b_neg =b_signed&b[15];
    assign a_mag=a_neg?(~a+1):a;
    assign b_mag=b_neg?(~b+1):b;

    always@(posedge clk ) begin
        if(rst) begin
            product<=0;
            busy<=0;
            done<=0;
            cycle_counter<=0;
            neg_reg <=0;
            multiplicand<=0;
            multiplier<=0;
        end 
        else begin
             done<=!rst&&!abort&& busy&&(cycle_counter==16);
            busy <=!rst&&!abort&&((busy&& !done)||(!busy && start));
            if(abort||(!busy&&!start)||done) begin 
                cycle_counter<=0;
            end
            else if((!busy&&start)||busy) begin           
                if(cycle_counter==16) 
                    cycle_counter<=0;
                else begin
                    cycle_counter<=cycle_counter+1; 
                end
                if(IMPL=="ITER") begin
                    if(cycle_counter==0) begin 
                        neg_reg<=a_neg^b_neg;
                        multiplicand <={16'b0,a_mag};
                        multiplier<=b_mag;
                        product<=32'd0;
                    end
                    else if(cycle_counter==16)begin
                        if (neg_reg)
                            product <=~(product+(multiplier[0] ? multiplicand:32'd0)) +1;
                        else
                            product <= product+ (multiplier[0]?multiplicand:32'd0);
                    end
                    else begin
                        if (multiplier[0])
                            product<=product+multiplicand;
                        multiplicand<= multiplicand<<1;
                        multiplier<=multiplier>>1;
                    end
                      
                end
                else begin
                    if(cycle_counter==0) begin 
                        if (a_neg^b_neg)
                            product<=~({16'b0, a_mag}*{16'b0,b_mag})+1;
                        else
                            product <={16'b0,a_mag}*{16'b0,b_mag};
                    end
                end
            end
        end
    end
endmodule
`default_nettype wire