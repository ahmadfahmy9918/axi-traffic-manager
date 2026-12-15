`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Module Name: atm_ingress_port
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: Captures one upstream AXI ingress interface and buffers AW, AR metadata and W data beats
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

import atm_pkg::*;

module atm_ingress_port#(
    parameter int ID_W          = atm_pkg::ID_W,
    parameter int ADDR_W        = atm_pkg::ADDR_W,
    parameter int DATA_W        = atm_pkg::DATA_W,
    parameter int PORT_ID = 0, 
    //parameter int W_FIFO_DEPTH = 16 //safe first cut
    parameter int W_FIFO_DEPTH = 64
)(
    input logic aclk, aresetn,
    
    input logic aw_req_taken,
    input logic ar_req_taken,
    input logic w_pop,
    
    //***optional TODO: occupancy/debug flags 
    
    output logic aw_req_valid, 
    output aw_req_t aw_req_meta,
    
    output logic ar_req_valid, 
    output ar_req_t ar_req_meta,
    
    output logic w_fifo_valid, 
    output logic [DATA_W-1:0] w_fifo_data, 
    output logic [DATA_W/8-1:0] w_fifo_strb, 
    output logic w_fifo_last,
    
    //INGRESS AXI CHANNELS
        //Write Address
        input logic [ID_W-1:0] s_axi_inX_awid,
        input logic [ADDR_W-1:0] s_axi_inX_awaddr,
        input logic [7:0] s_axi_inX_awlen,
        input logic [2:0] s_axi_inX_awsize,
        input logic [1:0] s_axi_inX_awburst,
        input logic [3:0] s_axi_inX_awqos,
        input logic s_axi_inX_awvalid,
        output logic s_axi_inX_awready,
        
        //Write Data
        input logic [DATA_W-1:0] s_axi_inX_wdata,
        input logic [DATA_W/8-1:0] s_axi_inX_wstrb,
        input logic s_axi_inX_wlast,
        input logic s_axi_inX_wvalid,
        output logic s_axi_inX_wready,
        
        //Read Address
        input logic [ID_W-1:0] s_axi_inX_arid,
        input logic [ADDR_W-1:0] s_axi_inX_araddr,
        input logic [7:0] s_axi_inX_arlen,
        input logic [2:0] s_axi_inX_arsize,
        input logic [1:0] s_axi_inX_arburst,
        input logic [3:0] s_axi_inX_arqos,
        input logic s_axi_inX_arvalid,
        output logic s_axi_inX_arready
    );
    
    //W FIFO Pointer Width storage,  base-2 log cieling of W_FIFO_DEPTH parameter 
    localparam int FPTR_W = $clog2(W_FIFO_DEPTH);
    
    //AW and AR flags and holding REGs
    logic aw_held;
    logic ar_held;
    
    //Write Data signals
    (* ram_style = "distributed" *) logic [DATA_W-1:0] w_mem_data [W_FIFO_DEPTH-1:0];
    (* ram_style = "distributed" *) logic [DATA_W/8-1:0] w_mem_strb [W_FIFO_DEPTH-1:0];
    (* ram_style = "distributed" *) logic w_mem_last [W_FIFO_DEPTH-1:0];
    
    logic [FPTR_W-1:0] w_wr_ptr;
    logic [FPTR_W-1:0] w_rd_ptr;
    logic [FPTR_W:0] w_count; //one bit wider than pointers to distinguish full from empty
    
    logic w_full;
    logic w_empty;
    
    //AR capture block
    always_ff @(posedge aclk) begin
        if(!aresetn) begin
            ar_held <= 1'b0;   
        end else begin
            if(s_axi_inX_arvalid && s_axi_inX_arready) begin
                ar_req_meta <= '{PORT_ID, s_axi_inX_arid, 
                s_axi_inX_araddr, s_axi_inX_arlen, s_axi_inX_arsize,
                 s_axi_inX_arburst, s_axi_inX_arqos};
                 
                ar_held <= 1'b1;
            end else if(ar_req_taken) begin
                ar_held <= 1'b0; 
            end
        end    
    end
    
    //AW capture block
    always_ff @(posedge aclk) begin
        if(!aresetn) begin 
            aw_held <= 1'b0;
        end else begin
            if(s_axi_inX_awvalid && s_axi_inX_awready) begin
                aw_req_meta <= '{PORT_ID, s_axi_inX_awid, 
                s_axi_inX_awaddr, s_axi_inX_awlen, s_axi_inX_awsize,
                 s_axi_inX_awburst, s_axi_inX_awqos};
                 
                aw_held <= 1'b1;
            end else if(aw_req_taken) begin
                aw_held <= 1'b0;
            end
        end
    end
    
    //W capture block
    always_ff @(posedge aclk) begin
        if(!aresetn) begin
            w_wr_ptr <= '0;
            w_rd_ptr <= '0;
            w_count <= '0;
        end else begin 
            //push
            if(s_axi_inX_wvalid && s_axi_inX_wready) begin
                w_wr_ptr <= w_wr_ptr + 1;
            end
            
            //pop
            if(w_pop && !w_empty) begin
                w_rd_ptr <= w_rd_ptr + 1;
            end
            
            //if push and pop w_count = w_count + 1 - 1 = w_count
            if ((s_axi_inX_wvalid && s_axi_inX_wready) && !(w_pop && !w_empty))//push only
                w_count <= w_count + 1;
            else if ((w_pop && !w_empty) && !(s_axi_inX_wvalid && s_axi_inX_wready)) //pop only
                w_count <= w_count - 1;
        end
    end
    
        //W FIFO storage: no reset, so Vivado maps it to distributed RAM (LUTRAM)
    always_ff @(posedge aclk) begin
        if(s_axi_inX_wvalid && s_axi_inX_wready) begin
            w_mem_data[w_wr_ptr] <= s_axi_inX_wdata;
            w_mem_strb[w_wr_ptr] <= s_axi_inX_wstrb;
            w_mem_last[w_wr_ptr] <= s_axi_inX_wlast;
        end
    end

    assign s_axi_inX_arready = !ar_held;
    assign ar_req_valid = ar_held;
    assign s_axi_inX_awready = !aw_held;
    assign aw_req_valid = aw_held;
    
    assign w_full = (w_count == W_FIFO_DEPTH);
    assign w_empty = (w_count == 0);
    assign s_axi_inX_wready = !w_full;
    
    assign w_fifo_valid = !w_empty;
    assign w_fifo_data = w_mem_data[w_rd_ptr];
    assign w_fifo_strb = w_mem_strb[w_rd_ptr];
    assign w_fifo_last = w_mem_last[w_rd_ptr];
    
endmodule
