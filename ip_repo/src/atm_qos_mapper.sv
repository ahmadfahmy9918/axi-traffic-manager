`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Module Name: atm_qos_mapper
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: Produces outgoing QoS values - pass-through or per-port software override
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

import atm_pkg::*;

module atm_qos_mapper#(
    parameter int N_INGRESS = atm_pkg::N_INGRESS
)(
    input logic qos_override_en,
    
    input logic [1:0] aw_grant_idx,
    input aw_req_t aw_grant_meta,
    input logic [3:0] awqos_values [N_INGRESS-1:0],
    
    input logic [1:0] ar_grant_idx,
    input ar_req_t ar_grant_meta,
    input logic [3:0] arqos_values [N_INGRESS-1:0],
    
    output logic [3:0] mapped_awqos,
    output logic [3:0] mapped_arqos
    );
    
    always_comb begin
        //qos pass-through
        mapped_awqos = aw_grant_meta.qos_in;
        mapped_arqos = ar_grant_meta.qos_in;
    
        //qos override
        if (qos_override_en) begin
            if (aw_grant_idx < N_INGRESS)
                mapped_awqos = awqos_values[aw_grant_idx];
    
            if (ar_grant_idx < N_INGRESS)
                mapped_arqos = arqos_values[ar_grant_idx];
        end
    end
    
endmodule
