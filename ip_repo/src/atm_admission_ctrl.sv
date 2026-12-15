`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Module Name: atm_admission_ctrl
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: Per-port outstanding transaction admission control with configurable caps
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

import atm_pkg::*;

module atm_admission_ctrl#(
    parameter int N_INGRESS = atm_pkg::N_INGRESS,
    parameter int CNT_W = atm_pkg::CNT_W
)(
    input logic aclk, aresetn,
    
    input logic aw_grant_valid, //unused in module but left for future flexibility 
    input logic aw_issue,
    input logic [1:0] aw_grant_idx,
    
    input logic ar_grant_valid, //unused in module but left for future flexibility 
    input logic ar_issue,
    input logic [1:0] ar_grant_idx,
    
    input logic [N_INGRESS-1:0] wr_done,
    input logic [N_INGRESS-1:0] rd_done,
    
    input logic [CNT_W-1:0] wr_cap [N_INGRESS-1:0],
    input logic [CNT_W-1:0] rd_cap [N_INGRESS-1:0],

    output logic ar_admit_ok,
    output logic aw_admit_ok,
    output logic [CNT_W-1:0] rd_outstanding [N_INGRESS-1:0],
    output logic [CNT_W-1:0] wr_outstanding [N_INGRESS-1:0]   
    );
    
    localparam int OUT_W = 8; //outstanding counters; caps saturate at 255 in the CSR
    
    logic [OUT_W-1:0] rd_out_q [N_INGRESS-1:0];
    logic [OUT_W-1:0] wr_out_q [N_INGRESS-1:0];
    logic [N_INGRESS-1:0] rd_below_cap, wr_below_cap;
    
    always_ff @(posedge aclk) begin
        if(!aresetn) begin
            rd_out_q <= '{default: 0};
            wr_out_q <= '{default: 0};
        end else begin
            for(int i=0; i < N_INGRESS; i++) begin
                if(((ar_issue) && (ar_grant_idx == i)) && !(rd_done[i])) begin
                    rd_out_q[i] <= rd_out_q[i] + 1;
                end
                if(((aw_issue) && aw_grant_idx == i) && !(wr_done[i])) begin
                    wr_out_q[i] <= wr_out_q[i] + 1;
                end 
                
                if((rd_done[i]) && !((ar_issue) && (ar_grant_idx == i))) begin
                    rd_out_q[i] <= rd_out_q[i] - 1;
                end
                if((wr_done[i]) && !((aw_issue) && (aw_grant_idx == i))) begin
                    wr_out_q[i] <= wr_out_q[i] - 1;
                end
            end
        end
    end
    
    always_comb begin
        for(int i=0; i < N_INGRESS; i++) begin
            rd_below_cap[i] = (rd_out_q[i] < rd_cap[i][OUT_W-1:0]);
            wr_below_cap[i] = (wr_out_q[i] < wr_cap[i][OUT_W-1:0]);
            rd_outstanding[i] = CNT_W'(rd_out_q[i]);
            wr_outstanding[i] = CNT_W'(wr_out_q[i]);
        end
    end
    
    assign aw_admit_ok = wr_below_cap[aw_grant_idx];
    assign ar_admit_ok = rd_below_cap[ar_grant_idx];
    
endmodule
