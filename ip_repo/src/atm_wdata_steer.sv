`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Module Name: atm_wdata_steer
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: W-channel ownership FSM - locks to winning port after AW issue
//              and streams burst data. Exposes wsteer_ready to prevent the egress
//              mux from issuing a new AW while a burst is still in progress.
//
// Revision:
// Revision 0.0
//
//////////////////////////////////////////////////////////////////////////////////

import atm_pkg::*;

module atm_wdata_steer#(
    parameter int N_INGRESS = atm_pkg::N_INGRESS,
    parameter int DATA_W        = atm_pkg::DATA_W
)(
    input logic aclk, aresetn,
    
    input logic aw_issue,
    input logic [1:0] aw_issue_idx,
    input logic [7:0] aw_issue_len,
    
    input logic [N_INGRESS-1:0] w_fifo_valid,
    input logic [DATA_W-1:0] w_fifo_data [N_INGRESS-1:0],
    input logic [DATA_W/8-1:0] w_fifo_strb [N_INGRESS-1:0],
    input logic [N_INGRESS-1:0] w_fifo_last,
     
    output logic [DATA_W-1:0] m_axi_out_wdata,
    output logic [DATA_W/8-1:0] m_axi_out_wstrb,
    output logic m_axi_out_wlast,
    output logic m_axi_out_wvalid,
    input logic m_axi_out_wready,
    
    output logic [N_INGRESS-1:0] w_pop,
    
    // NEW: tells egress mux "safe to issue another AW"
    (* MARK_DEBUG = "TRUE" *) output logic wsteer_ready
    );
    
    logic owner_valid; //state: IDLE - owner_valid=0, and ACTIVE owner_valid=1
    logic [1:0] owner_idx; //which port owns the W channel
    logic [7:0] beats_remaining; //how many beats left - including current
    
    always_ff @(posedge aclk) begin
        if(!aresetn) begin
            owner_valid <= 0;
            owner_idx <= '0;
            beats_remaining <= '0;
        end else begin
            if(owner_valid) begin //ACTIVE
                if(m_axi_out_wvalid && m_axi_out_wready) begin
                    beats_remaining <= beats_remaining - 1'b1;
                    owner_valid <= (beats_remaining == 8'd1) ? 1'd0 : 1'd1;
                end
            end else if(aw_issue) begin //IDLE
                owner_idx <= aw_issue_idx;
                beats_remaining <= aw_issue_len + 1;
                owner_valid <= 1'b1;
            end
        end
    end
    
    always_comb begin
        w_pop = '0;
        if(owner_valid && m_axi_out_wvalid && m_axi_out_wready) 
            w_pop[owner_idx] = 1'b1;
    end
    
    assign m_axi_out_wvalid = owner_valid && w_fifo_valid[owner_idx];
    assign m_axi_out_wdata = w_fifo_data[owner_idx];
    assign m_axi_out_wstrb = w_fifo_strb[owner_idx];
    assign m_axi_out_wlast = w_fifo_last[owner_idx];
    
    /*
    // Ready when idle, or when last beat is completing this cycle
    assign wsteer_ready = !owner_valid || 
                          (beats_remaining == 8'd1 && m_axi_out_wvalid && m_axi_out_wready);
                          */
                          
    // Ready ONLY when idle. The last-beat optimization creates a race:
    // wsteer_ready goes high combinationally on last beat, aw_issue fires,
    // but FSM is in ACTIVE branch so aw_issue is dropped -> deadlock.
    // Cost: 1 idle cycle between write bursts (~6% throughput loss at LEN=15).
    assign wsteer_ready = !owner_valid;
    
endmodule
