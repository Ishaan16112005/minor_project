`timescale 1ns/1ps

module lsu (
    // inputs from decoder (control signals)
    input [2:0] lsu_ctrl_i,
    input load_inst_i,
    input store_inst_i,
    //input from excute block
    input [31:0] ex_out_i, 
    //mask 
    output reg [3:0] mem_mask_o,
    // sign extender signals 
    output reg [1:0] byte_offset_o,
    output reg [2:0] sign_ext_o,
    // mem addr 
    output reg [31:0] mem_addr_o,
    //invalid mem 
    output reg invalid_mem_access_o
);

always @(*) begin
    mem_addr_o = 32'b0;
    mem_mask_o = 4'b0000;
    sign_ext_o = 3'b000;
    byte_offset_o = 2'b00;
    invalid_mem_access_o =1'b0;
    case (lsu_ctrl_i)
        3'b010:begin
            if (ex_out_i[1:0] != 2'b00) begin
            invalid_mem_access_o = 1'b1;
            end else invalid_mem_access_o = 1'b0;    
        end
        3'b001,3'b101:begin
            if (ex_out_i[0] != 1'b0) begin
            invalid_mem_access_o = 1'b1;
            end else invalid_mem_access_o = 1'b0; 
        end 
        default:invalid_mem_access_o = 1'b0; 
    endcase
    if (load_inst_i && ~invalid_mem_access_o)begin
        byte_offset_o = ex_out_i[1:0] ;
        mem_addr_o = {ex_out_i[31:2], {2{1'b0}}};
        sign_ext_o = lsu_ctrl_i;
    end else if (store_inst_i && ~invalid_mem_access_o) begin 
        mem_addr_o = {ex_out_i[31:2], {2{1'b0}}};
        case (lsu_ctrl_i)
            3'b000:begin
                case ({ex_out_i[1:0]})
                    2'b00:mem_mask_o = 4'b0001;
                    2'b01:mem_mask_o = 4'b0010;
                    2'b10:mem_mask_o = 4'b0100;
                    2'b11:mem_mask_o = 4'b1000;
                    default:mem_mask_o = 4'b0000;
                endcase
            end
            3'b001: begin
                case ({ex_out_i[1]})
                    1'b0:mem_mask_o = 4'b0011;
                    1'b1:mem_mask_o = 4'b1100;
                    default:mem_mask_o = 4'b0000;
                endcase
            end
            3'b010: mem_mask_o = 4'b1111; 
            default: mem_mask_o = 4'b0000;
        endcase
    end else begin
        mem_addr_o = 32'b0;
        mem_mask_o = 4'b0000;
        sign_ext_o = 3'b000;
    end
end
    
endmodule
