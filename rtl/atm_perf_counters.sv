`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Module Name: atm_perf_counters
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: Accumulates per-port issue, completion, byte, stall, and latency counters
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

import atm_pkg::*;

module atm_perf_counters #(
    parameter int N_INGRESS = atm_pkg::N_INGRESS,
    parameter int CNT_W = atm_pkg::CNT_W,
    parameter int DATA_W = atm_pkg::DATA_W,
    parameter int LAT_W = atm_pkg::LAT_W
)(
    input logic aclk, aresetn,
    
    input logic clear_counters,
    input logic exp_active,
    
    input logic [N_INGRESS-1:0] rd_issue,                                                                
    input logic [N_INGRESS-1:0] wr_issue,                                                   
    input logic [N_INGRESS-1:0] rd_done_pulse,
    input logic [N_INGRESS-1:0] wr_done_pulse,
    input logic [N_INGRESS-1:0] stall_arb,
    input logic [N_INGRESS-1:0] stall_admit, 
    input logic [LAT_W-1:0] rd_latency_sample [N_INGRESS-1:0],
    input logic [LAT_W-1:0] wr_latency_sample [N_INGRESS-1:0],
    
    input  logic [7:0] rd_done_len [N_INGRESS-1:0],
    input  logic [7:0] wr_done_len [N_INGRESS-1:0],
    
    output logic [CNT_W-1:0] issued_rd_count [N_INGRESS-1:0],
    output logic [CNT_W-1:0] issued_wr_count [N_INGRESS-1:0],
    output logic [CNT_W-1:0] comp_rd_count [N_INGRESS-1:0],
    output logic [CNT_W-1:0] comp_wr_count [N_INGRESS-1:0],
    output logic [CNT_W-1:0] byte_rd_count [N_INGRESS-1:0],
    output logic [CNT_W-1:0] byte_wr_count [N_INGRESS-1:0],
    output logic [CNT_W-1:0] stall_arb_count [N_INGRESS-1:0],
    output logic [CNT_W-1:0] stall_admit_count [N_INGRESS-1:0],
    output logic [CNT_W-1:0] lat_sum [N_INGRESS-1:0],
    output logic [CNT_W-1:0] max_latency [N_INGRESS-1:0],
    
    //latency histogram bins per port
    //   bin0: 0-4 cycles,  bin1: 5-16 cycles,
    //   bin2: 17-64 cycles, bin3: 65+ cycles
    output logic [CNT_W-1:0] lat_bin0 [N_INGRESS-1:0],
    output logic [CNT_W-1:0] lat_bin1 [N_INGRESS-1:0],
    output logic [CNT_W-1:0] lat_bin2 [N_INGRESS-1:0],
    output logic [CNT_W-1:0] lat_bin3 [N_INGRESS-1:0]
    );
    
    localparam int BEAT_BYTES = DATA_W / 8;   // 8 for 64-bit data

    
    always_ff @(posedge aclk) begin
        if(!aresetn || clear_counters) begin
            for(int i=0; i< N_INGRESS; i++) begin
                issued_rd_count[i] <= '0;
                issued_wr_count[i] <= '0;
                comp_rd_count[i] <= '0;
                comp_wr_count[i] <= '0;
                byte_rd_count[i] <= '0;
                byte_wr_count[i] <= '0;
                stall_arb_count[i] <= '0;
                stall_admit_count[i] <= '0;
                lat_sum[i] <= '0;
                max_latency[i] <= '0;
                lat_bin0[i] <= '0;
                lat_bin1[i] <= '0;
                lat_bin2[i] <= '0;
                lat_bin3[i] <= '0;
            end
        end else if (exp_active) begin
            //count em up 
            for(int i=0; i < N_INGRESS; i++) begin
                issued_rd_count[i] <= (rd_issue[i]) ? issued_rd_count[i] + 1'd1 : issued_rd_count[i];
                issued_wr_count[i] <= (wr_issue[i]) ? issued_wr_count[i] + 1'd1 : issued_wr_count[i];
                
                comp_rd_count[i] <= (rd_done_pulse[i]) ? comp_rd_count[i] + 1'd1 : comp_rd_count[i];
                comp_wr_count[i] <= (wr_done_pulse[i]) ? comp_wr_count[i] + 1'd1 : comp_wr_count[i];
                
                stall_arb_count[i] <= (stall_arb[i]) ? stall_arb_count[i] + 1'd1 : stall_arb_count[i];
                stall_admit_count[i] <= (stall_admit[i]) ? stall_admit_count[i] + 1'd1 : stall_admit_count[i];
                
                lat_sum[i] <= (rd_done_pulse[i]) ? lat_sum[i] + rd_latency_sample[i] : lat_sum[i];
                
                if (rd_done_pulse[i])
                    byte_rd_count[i] <= byte_rd_count[i]
                        + (({24'd0, rd_done_len[i]} + 1) * BEAT_BYTES);
                if (wr_done_pulse[i])
                    byte_wr_count[i] <= byte_wr_count[i]
                        + (({24'd0, wr_done_len[i]} + 1) * BEAT_BYTES);
                
                if (rd_done_pulse[i] && rd_latency_sample[i] > max_latency[i])
                    max_latency[i] <= rd_latency_sample[i];
                    
                if (rd_done_pulse[i]) begin
                    if (rd_latency_sample[i] <= 4)
                        lat_bin0[i] <= lat_bin0[i] + 1;
                    else if (rd_latency_sample[i] <= 16)
                        lat_bin1[i] <= lat_bin1[i] + 1;
                    else if (rd_latency_sample[i] <= 64)
                        lat_bin2[i] <= lat_bin2[i] + 1;
                    else
                        lat_bin3[i] <= lat_bin3[i] + 1;
                end
            end
        end    
    end
    
endmodule