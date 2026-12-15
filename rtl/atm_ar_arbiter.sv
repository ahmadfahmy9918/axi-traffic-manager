`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Module Name: atm_ar_arbiter
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: Read address arbiter - fixed-priority or round-robin selection among ingress ports
//              Modes: 0=fixed priority, 1=round-robin.
//              Aging overlay: if aging_thresh > 0, any port waiting longer than
//              aging_thresh cycles gets temporarily boosted to highest priority,
//              regardless of base mode. Prevents starvation under fixed priority.
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

import atm_pkg::*;

module atm_ar_arbiter#(
    parameter int N_INGRESS = atm_pkg::N_INGRESS
)(
    input logic aclk, aresetn,
    input logic ar_mode,
    input logic [2:0] priority_cfg,
    input logic [N_INGRESS-1:0] enable_mask,
    input logic [31:0] aging_thresh, //0=diabled, >0 = cycle threshold

    
    input logic grant_taken,
    input logic [N_INGRESS-1:0] ar_req_valid, 
    input ar_req_t [N_INGRESS-1:0] ar_req_meta,
    
    output logic ar_grant_valid,
    output logic [1:0] ar_grant_idx,
    output ar_req_t ar_grant_meta
    );
    
    logic [1:0] pri_order [0:2];
    logic [N_INGRESS-1:0] eligible;
    logic [1:0] rr_ptr; //RR last-served pointer
    logic [1:0] winner; //selected port index
    logic found; // win flag
    
    //per-port aging counters
    logic [15:0] wait_cnt [N_INGRESS-1:0];
    logic [N_INGRESS-1:0] aged, aged_q;
    
    //per-port wait counters: saturate at 16 bits, clear on grant or when not requesting
    always_ff @(posedge aclk) begin
        if(!aresetn) begin
            for(int i=0; i < N_INGRESS; i++)
                wait_cnt[i] <= '0;
        end else begin
            for(int i=0; i < N_INGRESS; i++) begin
                if(eligible[i] && !(found && grant_taken && winner == i[1:0]))
                    wait_cnt[i] <= (wait_cnt[i] == '1) ? wait_cnt[i] : wait_cnt[i] + 1'b1;
                else
                    wait_cnt[i] <= '0;
            end
        end
    end

    always_ff @(posedge aclk) begin
        if(!aresetn)
            aged_q <= '0;
        else
            for(int i=0; i < N_INGRESS; i++) begin
                aged_q[i] <= (aging_thresh[15:0] != '0) && (wait_cnt[i] >= aging_thresh[15:0]);

        end
    end

    always_comb begin
        for(int i=0; i < N_INGRESS; i++)
            aged[i] = aged_q[i] && eligible[i];
    end
    
    always_comb begin
        case(priority_cfg)
            3'd0: pri_order = '{2'd0, 2'd1, 2'd2};
            3'd1: pri_order = '{2'd0, 2'd2, 2'd1};
            3'd2: pri_order = '{2'd1, 2'd0, 2'd2};
            default: pri_order = '{2'd0, 2'd1, 2'd2};
        endcase 
    end
    
    always_comb begin
        found = 1'b0;
        winner = 2'd0;
        
        if(|aged) begin
            for(int i=0; i < N_INGRESS; i++) begin
                if (!found && aged[i]) begin
                    winner = i[1:0];
                    found = 1'b1;
                end
            end
        end else if(ar_mode == 1'b0) begin //fixed priority 
            for(int i=0; i < N_INGRESS; i++) begin
                if(!found && eligible[pri_order[i]]) begin
                    winner = pri_order[i];
                    found = 1'b1;
                end
            end
        end else begin //Round-robin
            logic [1:0] cand;
            for(int i=0; i < N_INGRESS; i++) begin
                cand = (rr_ptr + 1'b1 + i) %3;
                if(!found && eligible[cand]) begin
                    winner = cand;
                    found = 1'b1;
                end
            end
        end    
    end
    
    always_ff @(posedge aclk) begin
        if(!aresetn) 
            rr_ptr <= '0;
        else if(found && grant_taken)
            rr_ptr <= winner;
    end
    
    assign eligible = ar_req_valid & enable_mask;
    assign ar_grant_valid = found;
    assign ar_grant_idx = winner;
    
    assign ar_grant_meta = ar_req_meta[winner];
    
endmodule
