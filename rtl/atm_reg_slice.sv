`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Module Name: atm_reg_slice
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: Full valid/ready register slice (2-entry skid buffer) for one
//              AXI channel. Every output is driven from a flop:
//                - m_valid / m_data : registered, so the payload stays stable
//                  while m_valid is high and m_ready is low (AXI requirement)
//                - s_ready          : registered (= skid entry empty), so there
//                  is no combinational m_ready -> s_ready path through the slice
//              Sustains one transfer per cycle; adds one cycle of latency.
//////////////////////////////////////////////////////////////////////////////////

module atm_reg_slice #(
    parameter int W = 8
)(
    input logic aclk,
    input logic aresetn,
    
    input logic s_valid,
    output logic s_ready, 
    input logic [W-1:0] s_data, 
    
    output logic m_valid,
    input logic m_ready,
    output logic [W-1:0] m_data = '0
    );
    
    logic skid_valid;
    logic [W-1:0] skid_data = '0;
    
    assign s_ready = !skid_valid;

    //control: output register loads whenevr it is empty or being drained
    always_ff @(posedge aclk) begin
        if (!aresetn) begin
            m_valid <= 1'b0;
            skid_valid <= 1'b0;
        end else if (m_ready || !m_valid) begin
            if (skid_valid) begin
                m_valid <= 1'b1; //drain the skid entry first
                skid_valid <= 1'b0;
            end else begin
                m_valid <= s_valid; //pass-through load
            end
        end else if (s_valid && s_ready) begin
            skid_valid <= 1'b1; //otuput stalled: park the beat
        end
    end
    
    //data: no reset, so it packs into plain flops with clock enable
    always_ff @(posedge aclk) begin
        if (m_ready || !m_valid)
            m_data <= skid_valid ? skid_data : s_data;
        if (s_ready)
            skid_data <= s_data;
    end
    
endmodule
