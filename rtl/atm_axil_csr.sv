`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Module Name: atm_axil_csr
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: AXI-Lite register bank for software-visible configuration and status readback
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

import atm_pkg::*;

module atm_axil_csr#(
    parameter int CNT_W = atm_pkg::CNT_W,
    parameter int N_INGRESS = atm_pkg::N_INGRESS,
    parameter int AXIL_ADDR_W = atm_pkg::AXIL_ADDR_W
)(
    input logic aclk, aresetn,

    //Control and config 
    output logic ctrl_enable, ctrl_soft_reset, ctrl_exp_start, ctrl_exp_stop, 
    output logic ar_mode, aw_mode, 
    output logic [N_INGRESS-1:0] ingress_enable_mask,
    output logic [2:0] priority_cfg,
    output logic qos_override_en, 
    output logic [31:0] aging_thresh,
    
    //Outstandning caps, and QoS config
    output logic [CNT_W-1:0] rd_cap [N_INGRESS-1:0],
    output logic [CNT_W-1:0] wr_cap [N_INGRESS-1:0],
    output logic [3:0] arqos_cfg [N_INGRESS-1:0],
    output logic [3:0] awqos_cfg [N_INGRESS-1:0],
    
    //Counter control
    output logic clear_counters, latch_snapshot,
        //optional TODO: debug mode control 
    
    //Status
    input logic [CNT_W-1:0] status_flags,
    input logic [CNT_W-1:0] rd_outstanding [N_INGRESS-1:0],
    input logic [CNT_W-1:0] wr_outstanding [N_INGRESS-1:0],
    input logic [1:0] curr_ar_winner, curr_aw_winner,
    
    //Performance, byte, stall, global cycle counters, and lat bins
    input logic [CNT_W-1:0] issued_rd_count [N_INGRESS-1:0],
    input logic [CNT_W-1:0] issued_wr_count [N_INGRESS-1:0],
    input logic [CNT_W-1:0] comp_rd_count [N_INGRESS-1:0],
    input logic [CNT_W-1:0] comp_wr_count [N_INGRESS-1:0],
    input logic [CNT_W-1:0] byte_rd_count [N_INGRESS-1:0],
    input logic [CNT_W-1:0] byte_wr_count [N_INGRESS-1:0],
    input logic [CNT_W-1:0] stall_arb [N_INGRESS-1:0],
    input logic [CNT_W-1:0] stall_admit [N_INGRESS-1:0],
    input logic [CNT_W-1:0] lat_sum [N_INGRESS-1:0],
    input logic [CNT_W-1:0] max_latency [N_INGRESS-1:0],
    input logic [CNT_W-1:0] global_cycle_lo, 
    input logic [CNT_W-1:0] global_cycle_hi, 
    input  logic [CNT_W-1:0] lat_bin0 [N_INGRESS-1:0],
    input  logic [CNT_W-1:0] lat_bin1 [N_INGRESS-1:0],
    input  logic [CNT_W-1:0] lat_bin2 [N_INGRESS-1:0],
    input  logic [CNT_W-1:0] lat_bin3 [N_INGRESS-1:0],

    //AXI-Lite Slave Interface
    input logic [AXIL_ADDR_W-1:0] s_axil_ctrl_awaddr,
    input logic s_axil_ctrl_awvalid,
    output logic s_axil_ctrl_awready,
    
    input logic [31:0] s_axil_ctrl_wdata,
    input logic [3:0] s_axil_ctrl_wstrb,
    input logic s_axil_ctrl_wvalid,
    output logic s_axil_ctrl_wready,
    
    output logic [1:0] s_axil_ctrl_bresp,
    output logic s_axil_ctrl_bvalid,
    input logic s_axil_ctrl_bready,
    
    input logic [AXIL_ADDR_W-1:0] s_axil_ctrl_araddr,
    input logic s_axil_ctrl_arvalid,
    output logic s_axil_ctrl_arready,
    
    output logic [31:0] s_axil_ctrl_rdata,
    output logic [1:0] s_axil_ctrl_rresp,
    output logic s_axil_ctrl_rvalid,
    input logic s_axil_ctrl_rready
    );
    
    localparam logic [AXIL_ADDR_W-1:0] REG_CONTROL = 12'h000;
    localparam logic [AXIL_ADDR_W-1:0] REG_ARB_MODE = 12'h004;
    localparam logic [AXIL_ADDR_W-1:0] REG_ENABLE_MASK = 12'h008;
    localparam logic [AXIL_ADDR_W-1:0] REG_PRIORITY_CFG = 12'h00C;
    localparam logic [AXIL_ADDR_W-1:0] REG_QOS_CTRL = 12'h010;
    
    localparam logic [AXIL_ADDR_W-1:0] REG_RD_CAP_0 = 12'h020;
    localparam logic [AXIL_ADDR_W-1:0] REG_RD_CAP_1 = 12'h024;
    localparam logic [AXIL_ADDR_W-1:0] REG_RD_CAP_2 = 12'h028;
    localparam logic [AXIL_ADDR_W-1:0] REG_WR_CAP_0 = 12'h02C;
    localparam logic [AXIL_ADDR_W-1:0] REG_WR_CAP_1 = 12'h030;
    localparam logic [AXIL_ADDR_W-1:0] REG_WR_CAP_2 = 12'h034;
    
    localparam logic [AXIL_ADDR_W-1:0] REG_ARQOS_0 = 12'h040;
    localparam logic [AXIL_ADDR_W-1:0] REG_ARQOS_1 = 12'h044;
    localparam logic [AXIL_ADDR_W-1:0] REG_ARQOS_2 = 12'h048;
    localparam logic [AXIL_ADDR_W-1:0] REG_AWQOS_0 = 12'h04C;
    localparam logic [AXIL_ADDR_W-1:0] REG_AWQOS_1 = 12'h050;
    localparam logic [AXIL_ADDR_W-1:0] REG_AWQOS_2 = 12'h054;
    
    localparam logic [AXIL_ADDR_W-1:0] REG_COUNTER_CTRL = 12'h060;
    localparam logic [AXIL_ADDR_W-1:0] REG_DEBUG_CTRL = 12'h064;
    localparam logic [AXIL_ADDR_W-1:0] REG_AGING_THRESH = 12'h068;
    
    localparam logic [AXIL_ADDR_W-1:0] REG_STATUS_FLAGS = 12'h080;
    localparam logic [AXIL_ADDR_W-1:0] REG_RD_OUTSTANDING_0 = 12'h084;
    localparam logic [AXIL_ADDR_W-1:0] REG_RD_OUTSTANDING_1 = 12'h088;
    localparam logic [AXIL_ADDR_W-1:0] REG_RD_OUTSTANDING_2 = 12'h08C;
    localparam logic [AXIL_ADDR_W-1:0] REG_WR_OUTSTANDING_0 = 12'h090;
    localparam logic [AXIL_ADDR_W-1:0] REG_WR_OUTSTANDING_1 = 12'h094;
    localparam logic [AXIL_ADDR_W-1:0] REG_WR_OUTSTANDING_2 = 12'h098;
    localparam logic [AXIL_ADDR_W-1:0] REG_CURR_WINNERS = 12'h09C;
    
    localparam logic [AXIL_ADDR_W-1:0] REG_ISSUED_RD_0 = 12'h100;
    localparam logic [AXIL_ADDR_W-1:0] REG_ISSUED_RD_1 = 12'h104;
    localparam logic [AXIL_ADDR_W-1:0] REG_ISSUED_RD_2 = 12'h108;
    localparam logic [AXIL_ADDR_W-1:0] REG_ISSUED_WR_0 = 12'h10C;
    localparam logic [AXIL_ADDR_W-1:0] REG_ISSUED_WR_1 = 12'h110;
    localparam logic [AXIL_ADDR_W-1:0] REG_ISSUED_WR_2 = 12'h114;
    localparam logic [AXIL_ADDR_W-1:0] REG_COMP_RD_0 = 12'h118;
    localparam logic [AXIL_ADDR_W-1:0] REG_COMP_RD_1 = 12'h11C;
    localparam logic [AXIL_ADDR_W-1:0] REG_COMP_RD_2 = 12'h120;
    localparam logic [AXIL_ADDR_W-1:0] REG_COMP_WR_0 = 12'h124;
    localparam logic [AXIL_ADDR_W-1:0] REG_COMP_WR_1 = 12'h128;
    localparam logic [AXIL_ADDR_W-1:0] REG_COMP_WR_2 = 12'h12C;
    
    localparam logic [AXIL_ADDR_W-1:0] REG_BYTES_RD_0 = 12'h130;
    localparam logic [AXIL_ADDR_W-1:0] REG_BYTES_RD_1 = 12'h134;
    localparam logic [AXIL_ADDR_W-1:0] REG_BYTES_RD_2 = 12'h138;
    localparam logic [AXIL_ADDR_W-1:0] REG_BYTES_WR_0 = 12'h13C;
    localparam logic [AXIL_ADDR_W-1:0] REG_BYTES_WR_1 = 12'h140;
    localparam logic [AXIL_ADDR_W-1:0] REG_BYTES_WR_2 = 12'h144;
    
    localparam logic [AXIL_ADDR_W-1:0] REG_STALL_ARB_0 = 12'h148;
    localparam logic [AXIL_ADDR_W-1:0] REG_STALL_ARB_1 = 12'h14C;
    localparam logic [AXIL_ADDR_W-1:0] REG_STALL_ARB_2 = 12'h150;
    localparam logic [AXIL_ADDR_W-1:0] REG_STALL_ADMIT_0 = 12'h154;
    localparam logic [AXIL_ADDR_W-1:0] REG_STALL_ADMIT_1 = 12'h158;
    localparam logic [AXIL_ADDR_W-1:0] REG_STALL_ADMIT_2 = 12'h15C;
    
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_SUM_0 = 12'h160;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_SUM_1 = 12'h164;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_SUM_2 = 12'h168;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_MAX_0 = 12'h16C;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_MAX_1 = 12'h170;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_MAX_2 = 12'h174;
    
    localparam logic [AXIL_ADDR_W-1:0] REG_GLOBAL_CYCLE_LO = 12'h178;
    localparam logic [AXIL_ADDR_W-1:0] REG_GLOBAL_CYCLE_HI = 12'h17C;
    
    // latency histogram bin registers (read-only)
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_BIN0_0 = 12'h200;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_BIN0_1 = 12'h204;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_BIN0_2 = 12'h208;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_BIN1_0 = 12'h20C;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_BIN1_1 = 12'h210;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_BIN1_2 = 12'h214;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_BIN2_0 = 12'h218;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_BIN2_1 = 12'h21C;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_BIN2_2 = 12'h220;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_BIN3_0 = 12'h224;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_BIN3_1 = 12'h228;
    localparam logic [AXIL_ADDR_W-1:0] REG_LAT_BIN3_2 = 12'h22C;
    
    //HW counters are 8-bit (outstanding) / 16-bit (aging): clamp on write
    function automatic logic [CNT_W-1:0] sat_cap(input logic [31:0] v);
        return (|v[31:8]) ? CNT_W'(8'hFF) : CNT_W'(v[7:0]);
    endfunction
    
    function automatic logic [CNT_W-1:0] sat_age(input logic [31:0] v);
        return (|v[31:16]) ? 32'h0000_FFFF : {16'd0, v[15:0]};
    endfunction
    
    logic [AXIL_ADDR_W-1:0] awaddr_q;
    logic aw_seen;
    logic [31:0] wdata_q;
    logic [3:0] wstrb_q;
    logic w_seen;
    
    assign s_axil_ctrl_awready = !aw_seen;
    assign s_axil_ctrl_wready = !w_seen;
    assign s_axil_ctrl_bresp = 2'b00;
    
    
    
    always_ff @(posedge aclk) begin
        if(!aresetn) begin
            aw_seen <= 1'b0;
            w_seen <= 1'b0;
            awaddr_q <= '0;
            wdata_q  <= '0;
            wstrb_q  <= '0;
            s_axil_ctrl_bvalid <= 1'b0;
            
            //reset persistent regs here
            ctrl_enable <= 1'b0;
            ar_mode <= 1'b0;
            aw_mode <= 1'b0;
            ingress_enable_mask <= '1;
            priority_cfg <= 3'd0;
            qos_override_en <= 1'b0;
            aging_thresh <= '0;
            
            // reset caps to permissive defaults
            for (int i = 0; i < N_INGRESS; i++) begin
                rd_cap[i] <= CNT_W'(8'hFF);
                wr_cap[i] <= CNT_W'(8'hFF);
                arqos_cfg[i] <= 4'd0;
                awqos_cfg[i] <= 4'd0;
            end
            
            //reset pulse regs low
            ctrl_soft_reset <= 1'b0;
            ctrl_exp_start <= 1'b0;
            ctrl_exp_stop <= 1'b0;
            clear_counters <= 1'b0;
            latch_snapshot <= 1'b0;  
        end else begin 
            //default one-cycle pulses low
            ctrl_soft_reset <= 1'b0;
            ctrl_exp_start <= 1'b0;
            ctrl_exp_stop <= 1'b0;
            clear_counters <= 1'b0;
            latch_snapshot <= 1'b0; 
            
            //AW channel capture
            if(s_axil_ctrl_awvalid && s_axil_ctrl_awready) begin
                awaddr_q <= s_axil_ctrl_awaddr;
                aw_seen <= 1'b1;
            end
            
            //W channel capture
            if(s_axil_ctrl_wvalid && s_axil_ctrl_wready) begin
                wdata_q <= s_axil_ctrl_wdata;
                wstrb_q <= s_axil_ctrl_wstrb; //Day 4 simplification: wstrb captured but full-word writes assumed for first cut
                w_seen <= 1'b1;
            end
            
            //write commit (both captured)
            if(aw_seen && w_seen && !s_axil_ctrl_bvalid) begin
                unique case (awaddr_q) 
                    REG_CONTROL: begin
                        ctrl_enable <= wdata_q[0];
                        if(wdata_q[1]) ctrl_soft_reset <= 1'b1;
                        if(wdata_q[2]) ctrl_exp_start <= 1'b1;
                        if(wdata_q[3]) ctrl_exp_stop <= 1'b1;
                    end
                    REG_ARB_MODE: begin
                        ar_mode <= wdata_q[0];
                        aw_mode <= wdata_q[1];
                    end
                    REG_ENABLE_MASK: ingress_enable_mask <= wdata_q[N_INGRESS-1:0];
                    REG_PRIORITY_CFG: priority_cfg <= wdata_q[2:0];
                    REG_QOS_CTRL: qos_override_en <= wdata_q[0];
                    
                    REG_RD_CAP_0: rd_cap[0] <= sat_cap(wdata_q);
                    REG_RD_CAP_1: rd_cap[1] <= sat_cap(wdata_q);
                    REG_RD_CAP_2: rd_cap[2] <= sat_cap(wdata_q);
                    REG_WR_CAP_0: wr_cap[0] <= sat_cap(wdata_q);
                    REG_WR_CAP_1: wr_cap[1] <= sat_cap(wdata_q);
                    REG_WR_CAP_2: wr_cap[2] <= sat_cap(wdata_q);
    
                    REG_ARQOS_0: arqos_cfg[0] <= wdata_q[3:0];
                    REG_ARQOS_1: arqos_cfg[1] <= wdata_q[3:0];
                    REG_ARQOS_2: arqos_cfg[2] <= wdata_q[3:0];
                    REG_AWQOS_0: awqos_cfg[0] <= wdata_q[3:0];
                    REG_AWQOS_1: awqos_cfg[1] <= wdata_q[3:0];
                    REG_AWQOS_2: awqos_cfg[2] <= wdata_q[3:0];
                    
                    REG_COUNTER_CTRL: begin
                        if(wdata_q[0]) clear_counters <= 1'b1;
                        if(wdata_q[1]) latch_snapshot <= 1'b1;
                    end
                    
                    REG_DEBUG_CTRL: ;  // reserved, no-op
                    REG_AGING_THRESH: aging_thresh <= sat_age(wdata_q);
                    
                    default: ;
                endcase
                
                s_axil_ctrl_bvalid <= 1'b1;
                aw_seen <= 1'b0;
                w_seen <= 1'b0;
            end
            
            //B response handshake
            if(s_axil_ctrl_bvalid && s_axil_ctrl_bready)
                s_axil_ctrl_bvalid <= 1'b0;
        end
    end
    
    
    assign s_axil_ctrl_arready = !s_axil_ctrl_rvalid;
    assign s_axil_ctrl_rresp = 2'b00;
    
    always_ff @(posedge aclk) begin
        if(!aresetn) begin
            s_axil_ctrl_rvalid <= 1'b0;
            s_axil_ctrl_rdata <= '0;
        end else begin
            //AR and R capture
            if(s_axil_ctrl_arvalid && s_axil_ctrl_arready) begin
                unique case(s_axil_ctrl_araddr)
                    REG_CONTROL: s_axil_ctrl_rdata <= {28'd0, ctrl_exp_stop, ctrl_exp_start, ctrl_soft_reset, ctrl_enable};
                    REG_ARB_MODE: s_axil_ctrl_rdata <= {30'd0, aw_mode, ar_mode};
                    REG_ENABLE_MASK: s_axil_ctrl_rdata <= {{(32-N_INGRESS){1'b0}}, ingress_enable_mask};
                    REG_PRIORITY_CFG: s_axil_ctrl_rdata <= {29'd0, priority_cfg};
                    REG_QOS_CTRL: s_axil_ctrl_rdata <= {31'd0, qos_override_en};
                    
                    REG_RD_CAP_0: s_axil_ctrl_rdata <= rd_cap[0];
                    REG_RD_CAP_1: s_axil_ctrl_rdata <= rd_cap[1];
                    REG_RD_CAP_2: s_axil_ctrl_rdata <= rd_cap[2];
                    REG_WR_CAP_0: s_axil_ctrl_rdata <= wr_cap[0];
                    REG_WR_CAP_1: s_axil_ctrl_rdata <= wr_cap[1];
                    REG_WR_CAP_2: s_axil_ctrl_rdata <= wr_cap[2];
    
                    REG_ARQOS_0: s_axil_ctrl_rdata <= {28'd0, arqos_cfg[0]};
                    REG_ARQOS_1: s_axil_ctrl_rdata <= {28'd0, arqos_cfg[1]};
                    REG_ARQOS_2: s_axil_ctrl_rdata <= {28'd0, arqos_cfg[2]};
                    REG_AWQOS_0: s_axil_ctrl_rdata <= {28'd0, awqos_cfg[0]};
                    REG_AWQOS_1: s_axil_ctrl_rdata <= {28'd0, awqos_cfg[1]};
                    REG_AWQOS_2: s_axil_ctrl_rdata <= {28'd0, awqos_cfg[2]};
                    
                    REG_COUNTER_CTRL: s_axil_ctrl_rdata <= 32'd0;
                    REG_AGING_THRESH: s_axil_ctrl_rdata <= aging_thresh;
                    
                    REG_STATUS_FLAGS: s_axil_ctrl_rdata <= status_flags;
                    REG_CURR_WINNERS: s_axil_ctrl_rdata <= {26'd0, curr_aw_winner, 2'd0, curr_ar_winner};
                    
                    REG_RD_OUTSTANDING_0: s_axil_ctrl_rdata <= rd_outstanding[0];
                    REG_RD_OUTSTANDING_1: s_axil_ctrl_rdata <= rd_outstanding[1];
                    REG_RD_OUTSTANDING_2: s_axil_ctrl_rdata <= rd_outstanding[2];
                    REG_WR_OUTSTANDING_0: s_axil_ctrl_rdata <= wr_outstanding[0];
                    REG_WR_OUTSTANDING_1: s_axil_ctrl_rdata <= wr_outstanding[1];
                    REG_WR_OUTSTANDING_2: s_axil_ctrl_rdata <= wr_outstanding[2];
                    
                    REG_ISSUED_RD_0: s_axil_ctrl_rdata <= issued_rd_count[0];
                    REG_ISSUED_RD_1: s_axil_ctrl_rdata <= issued_rd_count[1];
                    REG_ISSUED_RD_2: s_axil_ctrl_rdata <= issued_rd_count[2];
                    REG_ISSUED_WR_0: s_axil_ctrl_rdata <= issued_wr_count[0];
                    REG_ISSUED_WR_1: s_axil_ctrl_rdata <= issued_wr_count[1];
                    REG_ISSUED_WR_2: s_axil_ctrl_rdata <= issued_wr_count[2];
                    
                    REG_COMP_RD_0: s_axil_ctrl_rdata <= comp_rd_count[0];
                    REG_COMP_RD_1: s_axil_ctrl_rdata <= comp_rd_count[1];
                    REG_COMP_RD_2: s_axil_ctrl_rdata <= comp_rd_count[2];
                    REG_COMP_WR_0: s_axil_ctrl_rdata <= comp_wr_count[0];
                    REG_COMP_WR_1: s_axil_ctrl_rdata <= comp_wr_count[1];
                    REG_COMP_WR_2: s_axil_ctrl_rdata <= comp_wr_count[2];
                    
                    REG_BYTES_RD_0: s_axil_ctrl_rdata <= byte_rd_count[0];
                    REG_BYTES_RD_1: s_axil_ctrl_rdata <= byte_rd_count[1];
                    REG_BYTES_RD_2: s_axil_ctrl_rdata <= byte_rd_count[2];
                    REG_BYTES_WR_0: s_axil_ctrl_rdata <= byte_wr_count[0];
                    REG_BYTES_WR_1: s_axil_ctrl_rdata <= byte_wr_count[1];
                    REG_BYTES_WR_2: s_axil_ctrl_rdata <= byte_wr_count[2];
                    
                    REG_STALL_ARB_0: s_axil_ctrl_rdata <= stall_arb[0];
                    REG_STALL_ARB_1: s_axil_ctrl_rdata <= stall_arb[1];
                    REG_STALL_ARB_2: s_axil_ctrl_rdata <= stall_arb[2];
                    REG_STALL_ADMIT_0: s_axil_ctrl_rdata <= stall_admit[0];
                    REG_STALL_ADMIT_1: s_axil_ctrl_rdata <= stall_admit[1];
                    REG_STALL_ADMIT_2: s_axil_ctrl_rdata <= stall_admit[2];
                    
                    REG_LAT_SUM_0: s_axil_ctrl_rdata <= lat_sum[0];
                    REG_LAT_SUM_1: s_axil_ctrl_rdata <= lat_sum[1];
                    REG_LAT_SUM_2: s_axil_ctrl_rdata <= lat_sum[2];
                    REG_LAT_MAX_0: s_axil_ctrl_rdata <= max_latency[0];
                    REG_LAT_MAX_1: s_axil_ctrl_rdata <= max_latency[1];
                    REG_LAT_MAX_2: s_axil_ctrl_rdata <= max_latency[2];
                    
                    REG_GLOBAL_CYCLE_LO: s_axil_ctrl_rdata <= global_cycle_lo;
                    REG_GLOBAL_CYCLE_HI: s_axil_ctrl_rdata <= global_cycle_hi;
                    
                    REG_LAT_BIN0_0: s_axil_ctrl_rdata <= lat_bin0[0];
                    REG_LAT_BIN0_1: s_axil_ctrl_rdata <= lat_bin0[1];
                    REG_LAT_BIN0_2: s_axil_ctrl_rdata <= lat_bin0[2];
                    REG_LAT_BIN1_0: s_axil_ctrl_rdata <= lat_bin1[0];
                    REG_LAT_BIN1_1: s_axil_ctrl_rdata <= lat_bin1[1];
                    REG_LAT_BIN1_2: s_axil_ctrl_rdata <= lat_bin1[2];
                    REG_LAT_BIN2_0: s_axil_ctrl_rdata <= lat_bin2[0];
                    REG_LAT_BIN2_1: s_axil_ctrl_rdata <= lat_bin2[1];
                    REG_LAT_BIN2_2: s_axil_ctrl_rdata <= lat_bin2[2];
                    REG_LAT_BIN3_0: s_axil_ctrl_rdata <= lat_bin3[0];
                    REG_LAT_BIN3_1: s_axil_ctrl_rdata <= lat_bin3[1];
                    REG_LAT_BIN3_2: s_axil_ctrl_rdata <= lat_bin3[2];
                    
                    default: s_axil_ctrl_rdata <= 32'hDEAD_BEEF;
                endcase
                s_axil_ctrl_rvalid <= 1'b1;     
                
            //R response handshake       
            end else if(s_axil_ctrl_rvalid && s_axil_ctrl_rready) begin
                s_axil_ctrl_rvalid <= 1'b0;
            end
        end
    end  
endmodule
