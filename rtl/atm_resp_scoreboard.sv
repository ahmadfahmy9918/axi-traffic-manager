`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Module Name: atm_resp_scoreboard
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: Routes returning R/B responses to correct ingress port using ID-to-port lookup tables
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

import atm_pkg::*;

module atm_resp_scoreboard #(
    parameter int ID_W = atm_pkg::ID_W,
    parameter int DATA_W = atm_pkg::DATA_W,
    parameter int N_INGRESS = atm_pkg::N_INGRESS,
    parameter int LAT_W = atm_pkg::LAT_W
)(
    input logic aclk, aresetn,
    
    input logic ar_issue, 
    input logic [1:0] ar_issue_idx,
    input logic [ID_W-1:0] ar_issue_id,
    input logic [7:0] ar_issue_len,
    
    input logic aw_issue, 
    input logic [1:0] aw_issue_idx,
    input logic [ID_W-1:0] aw_issue_id,
    input logic [7:0] aw_issue_len,
    
    //Completion pulses
    output logic [N_INGRESS-1:0] rd_done_pulse,
    output logic [N_INGRESS-1:0] wr_done_pulse,
     
    // latency outputs
    output logic [LAT_W-1:0] rd_latency_sample [N_INGRESS-1:0],
    output logic [LAT_W-1:0] wr_latency_sample [N_INGRESS-1:0],
    
    // burst len at completion (for byte counter fix)
    output logic [7:0] rd_done_len [N_INGRESS-1:0],
    output logic [7:0] wr_done_len [N_INGRESS-1:0],
    
    //SHARED EGRESS RESPONSE CHANNELS
        //Write Response 
        input logic [ID_W-1:0] m_axi_out_bid,
        input logic [1:0] m_axi_out_bresp,
        input logic m_axi_out_bvalid,
        output logic m_axi_out_bready,
        
        //Read Data 
        input logic [ID_W-1:0] m_axi_out_rid,
        input logic [DATA_W-1:0] m_axi_out_rdata,
        input logic [1:0] m_axi_out_rresp,
        input logic m_axi_out_rlast,
        input logic m_axi_out_rvalid,
        output logic m_axi_out_rready,
    
    //ROUTED INGRESS RESPONSE CHANNELS
        // Write Response Channel
        output logic [N_INGRESS-1:0][ID_W-1:0]    s_axi_in_bid,
        output logic [N_INGRESS-1:0][1:0]         s_axi_in_bresp,
        output logic [N_INGRESS-1:0]              s_axi_in_bvalid,
        input  logic [N_INGRESS-1:0]              s_axi_in_bready, 
        
        // Read Data Channel
        output logic [N_INGRESS-1:0][ID_W-1:0]    s_axi_in_rid,
        output logic [N_INGRESS-1:0][DATA_W-1:0]  s_axi_in_rdata,
        output logic [N_INGRESS-1:0][1:0]         s_axi_in_rresp,
        output logic [N_INGRESS-1:0]              s_axi_in_rlast,
        output logic [N_INGRESS-1:0]              s_axi_in_rvalid,
        input  logic [N_INGRESS-1:0]              s_axi_in_rready 
    );
    
    //ID-to-port lookup tables
    (* ram_style = "distributed" *) logic [1:0] rd_id_owner [0:(1<<ID_W)-1] = '{default: '0}; //64 entries, 2 bits each
    (* ram_style = "distributed" *) logic [1:0] wr_id_owner [0:(1<<ID_W)-1] = '{default: '0};
    
    // ID-to-len lookup tables
    (* ram_style = "distributed" *) logic [7:0]       rd_id_len   [0:(1<<ID_W)-1] = '{default: '0};
    (* ram_style = "distributed" *) logic [7:0]       wr_id_len   [0:(1<<ID_W)-1] = '{default: '0};
    
    //Latency tracking 
    logic [LAT_W-1:0] cycle_counter;
    (* ram_style = "distributed" *) logic [LAT_W-1:0] rd_start_cycle [0:(1<<ID_W)-1] = '{default: '0};
    (* ram_style = "distributed" *) logic [LAT_W-1:0] wr_start_cycle [0:(1<<ID_W)-1] = '{default: '0};
    
    //Response routing lookup results
    logic [1:0] r_dest; //which port gets current R resp
    logic [1:0] b_dest; //which port gets current B resp
    
    
    always_comb begin
        r_dest = rd_id_owner[m_axi_out_rid];
        b_dest = wr_id_owner[m_axi_out_bid];
   
        for(int i=0; i < N_INGRESS; i++) begin
            s_axi_in_bid[i] = m_axi_out_bid;
            s_axi_in_bresp[i] = m_axi_out_bresp;
            s_axi_in_rid[i] = m_axi_out_rid;
            s_axi_in_rdata[i] = m_axi_out_rdata;
            s_axi_in_rresp[i] = m_axi_out_rresp;
            s_axi_in_rlast[i] = m_axi_out_rlast;
            
            s_axi_in_bvalid[i] = m_axi_out_bvalid && (b_dest == i);
            s_axi_in_rvalid[i] = m_axi_out_rvalid && (r_dest == i);
            
            wr_done_pulse[i] = m_axi_out_bvalid && m_axi_out_bready && (b_dest == i);
            rd_done_pulse[i] = m_axi_out_rvalid && m_axi_out_rready && m_axi_out_rlast && (r_dest == i);
            
            rd_latency_sample[i] = '0;
            wr_latency_sample[i] = '0;
            
            rd_done_len[i] = '0;
            wr_done_len[i] = '0;
        end
        
        if (m_axi_out_rvalid && m_axi_out_rready && m_axi_out_rlast) begin
            rd_latency_sample[r_dest] = cycle_counter - rd_start_cycle[m_axi_out_rid];
            rd_done_len[r_dest] = rd_id_len[m_axi_out_rid];
        end

        if (m_axi_out_bvalid && m_axi_out_bready) begin
            wr_latency_sample[b_dest] = cycle_counter - wr_start_cycle[m_axi_out_bid];
            wr_done_len[b_dest] = wr_id_len[m_axi_out_bid]; 

        end
        
        m_axi_out_rready = s_axi_in_rready[r_dest];
        m_axi_out_bready = s_axi_in_bready[b_dest];
    end
    
    always_ff @(posedge aclk) begin
        if(!aresetn)
            cycle_counter <= '0;
        else
            cycle_counter <= cycle_counter + 1'd1;
    end

    always_ff @(posedge aclk) begin
        if(ar_issue) begin
            rd_id_owner[ar_issue_id] <= ar_issue_idx;
            rd_start_cycle[ar_issue_id] <= cycle_counter;
            rd_id_len[ar_issue_id] <= ar_issue_len;
        end
        if(aw_issue) begin
            wr_id_owner[aw_issue_id] <= aw_issue_idx;
            wr_start_cycle[aw_issue_id] <= cycle_counter;
            wr_id_len[aw_issue_id] <= aw_issue_len;
        end
    end
    
endmodule
