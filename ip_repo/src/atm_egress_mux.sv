`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Module Name: atm_egress_mux
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: Drives the shared egress AW/AR interface from granted metadata and generates per-port taken signals
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

import atm_pkg::*;

module atm_egress_mux#(
    parameter int ID_W          = atm_pkg::ID_W,
    parameter int ADDR_W        = atm_pkg::ADDR_W,
    parameter int N_INGRESS     = atm_pkg::N_INGRESS
)(
    input logic ctrl_enable,
    input logic aw_admit_ok,
    input logic aw_grant_valid,
    input aw_req_t aw_grant_meta,
    input logic [3:0] mapped_awqos,
    
    input logic ar_admit_ok,
    input logic ar_grant_valid,
    input ar_req_t ar_grant_meta,
    input logic [3:0] mapped_arqos,   
    (* MARK_DEBUG = "TRUE" *) input logic wsteer_ready,
    
    output logic [N_INGRESS-1:0] aw_req_taken,
    output logic [N_INGRESS-1:0] ar_req_taken,
    
    //EGRESS AXI CHANNEL
        //Write Address
        output logic [ID_W-1:0] m_axi_out_awid,
        output logic [ADDR_W-1:0] m_axi_out_awaddr,
        output logic [7:0] m_axi_out_awlen,
        output logic [2:0] m_axi_out_awsize,
        output logic [1:0] m_axi_out_awburst,
        output logic [3:0] m_axi_out_awqos,
        output logic m_axi_out_awvalid,
        input logic m_axi_out_awready,
        
        //Read Address 
        output logic [ID_W-1:0] m_axi_out_arid,
        output logic [ADDR_W-1:0] m_axi_out_araddr,
        output logic [7:0] m_axi_out_arlen,
        output logic [2:0] m_axi_out_arsize,
        output logic [1:0] m_axi_out_arburst,
        output logic [3:0] m_axi_out_arqos,
        output logic m_axi_out_arvalid,
        input logic m_axi_out_arready
    );
    
    assign m_axi_out_awid = aw_grant_meta.id;
    assign m_axi_out_awaddr = aw_grant_meta.addr;
    assign m_axi_out_awlen = aw_grant_meta.len;
    assign  m_axi_out_awsize = aw_grant_meta.size;
    assign m_axi_out_awburst = aw_grant_meta.burst;
    assign m_axi_out_awqos = mapped_awqos;
    
    assign m_axi_out_arid = ar_grant_meta.id;
    assign m_axi_out_araddr = ar_grant_meta.addr;
    assign m_axi_out_arlen = ar_grant_meta.len;
    assign m_axi_out_arsize = ar_grant_meta.size;
    assign m_axi_out_arburst = ar_grant_meta.burst;
    assign m_axi_out_arqos = mapped_arqos;
    
    assign m_axi_out_awvalid = aw_grant_valid && aw_admit_ok && ctrl_enable && wsteer_ready;
    assign m_axi_out_arvalid = ar_grant_valid && ar_admit_ok && ctrl_enable;
    
    always_comb begin
        aw_req_taken = '0;
        ar_req_taken = '0;
        
        if (aw_grant_meta.src_port < N_INGRESS)
            aw_req_taken[aw_grant_meta.src_port] = m_axi_out_awvalid && m_axi_out_awready;

        if (ar_grant_meta.src_port < N_INGRESS)
            ar_req_taken[ar_grant_meta.src_port] = m_axi_out_arvalid && m_axi_out_arready;
    end
    
endmodule