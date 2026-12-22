`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Module Name: axi_traffic_manager_top
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: Top-level module - 3-ingress, 1-egress AXI traffic manager with arbitration, admission control, QoS override, and performance counters
//
// Dependencies:
//
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
//
//////////////////////////////////////////////////////////////////////////////////

import atm_pkg::*;

module axi_traffic_manager_top #(
    parameter int ID_W          = atm_pkg::ID_W,
    parameter int ADDR_W        = atm_pkg::ADDR_W,
    parameter int DATA_W        = atm_pkg::DATA_W,
    parameter int AXIL_ADDR_W   = atm_pkg::AXIL_ADDR_W,
    parameter int N_INGRESS     = atm_pkg::N_INGRESS
)(
    input logic aclk, aresetn,

    //INGRESS [N_INGRESS-1:0] AXI CHANNELS
        // Write Address Channel
        input  logic [N_INGRESS-1:0][ID_W-1:0]    s_axi_in_awid,
        input  logic [N_INGRESS-1:0][ADDR_W-1:0]  s_axi_in_awaddr,
        input  logic [N_INGRESS-1:0][7:0]         s_axi_in_awlen,
        input  logic [N_INGRESS-1:0][2:0]         s_axi_in_awsize,
        input  logic [N_INGRESS-1:0][1:0]         s_axi_in_awburst,
        input  logic [N_INGRESS-1:0][3:0]         s_axi_in_awqos,
        input  logic [N_INGRESS-1:0]              s_axi_in_awvalid,
        output logic [N_INGRESS-1:0]              s_axi_in_awready,

        // Write Data Channel
        input  logic [N_INGRESS-1:0][DATA_W-1:0]  s_axi_in_wdata,
        input  logic [N_INGRESS-1:0][DATA_W/8-1:0] s_axi_in_wstrb,
        input  logic [N_INGRESS-1:0]              s_axi_in_wlast,
        input  logic [N_INGRESS-1:0]              s_axi_in_wvalid,
        output logic [N_INGRESS-1:0]              s_axi_in_wready,

        // Write Response Channel
        output logic [N_INGRESS-1:0][ID_W-1:0]    s_axi_in_bid,
        output logic [N_INGRESS-1:0][1:0]         s_axi_in_bresp,
        output logic [N_INGRESS-1:0]              s_axi_in_bvalid,
        input  logic [N_INGRESS-1:0]              s_axi_in_bready,

        // Read Address Channel
        input  logic [N_INGRESS-1:0][ID_W-1:0]    s_axi_in_arid,
        input  logic [N_INGRESS-1:0][ADDR_W-1:0]  s_axi_in_araddr,
        input  logic [N_INGRESS-1:0][7:0]         s_axi_in_arlen,
        input  logic [N_INGRESS-1:0][2:0]         s_axi_in_arsize,
        input  logic [N_INGRESS-1:0][1:0]         s_axi_in_arburst,
        input  logic [N_INGRESS-1:0][3:0]         s_axi_in_arqos,
        input  logic [N_INGRESS-1:0]              s_axi_in_arvalid,
        output logic [N_INGRESS-1:0]              s_axi_in_arready,

        // Read Data Channel
        output logic [N_INGRESS-1:0][ID_W-1:0]    s_axi_in_rid,
        output logic [N_INGRESS-1:0][DATA_W-1:0]  s_axi_in_rdata,
        output logic [N_INGRESS-1:0][1:0]         s_axi_in_rresp,
        output logic [N_INGRESS-1:0]              s_axi_in_rlast,
        output logic [N_INGRESS-1:0]              s_axi_in_rvalid,
        input  logic [N_INGRESS-1:0]              s_axi_in_rready,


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

        //Write Data
        output logic [DATA_W-1:0] m_axi_out_wdata,
        output logic [DATA_W/8-1:0] m_axi_out_wstrb,
        output logic m_axi_out_wlast,
        output logic m_axi_out_wvalid,
        input logic m_axi_out_wready,

        //Write Response
        input logic [ID_W-1:0] m_axi_out_bid,
        input logic [1:0] m_axi_out_bresp,
        input logic m_axi_out_bvalid,
        output logic m_axi_out_bready,

        //Read Address
        output logic [ID_W-1:0] m_axi_out_arid,
        output logic [ADDR_W-1:0] m_axi_out_araddr,
        output logic [7:0] m_axi_out_arlen,
        output logic [2:0] m_axi_out_arsize,
        output logic [1:0] m_axi_out_arburst,
        output logic [3:0] m_axi_out_arqos,
        output logic m_axi_out_arvalid,
        input logic m_axi_out_arready,

        //Read Data
        input logic [ID_W-1:0] m_axi_out_rid,
        input logic [DATA_W-1:0] m_axi_out_rdata,
        input logic [1:0] m_axi_out_rresp,
        input logic m_axi_out_rlast,
        input logic m_axi_out_rvalid,
        output logic m_axi_out_rready,

    //AXI-Lite Control Intrface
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


    // ---- INTERNAL SIGNALS ----
    //Ingress request signals
    logic [N_INGRESS-1:0] aw_req_valid;
    logic [N_INGRESS-1:0] ar_req_valid;
    aw_req_t [N_INGRESS-1:0] aw_req_meta;
    ar_req_t [N_INGRESS-1:0] ar_req_meta;

    logic [N_INGRESS-1:0] w_fifo_valid;
    logic [DATA_W-1:0] w_fifo_data [N_INGRESS-1:0];
    logic [DATA_W/8-1:0] w_fifo_strb [N_INGRESS-1:0];
    logic [N_INGRESS-1:0] w_fifo_last;

    //Arbiter outputs
    logic aw_grant_valid;
    logic [1:0] aw_grant_idx;
    aw_req_t aw_grant_meta;

    logic ar_grant_valid;
    logic [1:0] ar_grant_idx;
    ar_req_t ar_grant_meta;

    //Admission outputs
    logic aw_admit_ok, ar_admit_ok;
    logic [CNT_W-1:0] rd_outstanding [N_INGRESS-1:0];
    logic [CNT_W-1:0] wr_outstanding [N_INGRESS-1:0];

    //QoS mapper outputs
    logic [3:0] mapped_awqos;
    logic [3:0] mapped_arqos;

    //Egress pop/taken + issue events
    logic [N_INGRESS-1:0] aw_req_taken;
    logic [N_INGRESS-1:0] ar_req_taken;
    logic [N_INGRESS-1:0] w_pop;

    logic wsteer_ready;
    logic aw_issue, ar_issue;
    logic [1:0] aw_issue_idx, ar_issue_idx;
    logic [7:0] aw_issue_len;

    logic [31:0] aging_thresh;
    logic [7:0] rd_done_len [N_INGRESS-1:0];
    logic [7:0] wr_done_len [N_INGRESS-1:0];

    logic [CNT_W-1:0] lat_bin0 [N_INGRESS-1:0];
    logic [CNT_W-1:0] lat_bin1 [N_INGRESS-1:0];
    logic [CNT_W-1:0] lat_bin2 [N_INGRESS-1:0];
    logic [CNT_W-1:0] lat_bin3 [N_INGRESS-1:0];

    //Scoreboard outputs
    logic [N_INGRESS-1:0] rd_done_pulse, wr_done_pulse;
    logic [LAT_W-1:0] rd_latency_sample [N_INGRESS-1:0];
    logic [LAT_W-1:0] wr_latency_sample [N_INGRESS-1:0];

    //CSR control outputs
    logic ctrl_enable, ctrl_soft_reset, ctrl_exp_start, ctrl_exp_stop;
    logic ar_mode, aw_mode;
    logic [N_INGRESS-1:0] ingress_enable_mask;
    logic [2:0] priority_cfg;
    logic qos_override_en, clear_counters, latch_snapshot;

    logic [CNT_W-1:0] rd_cap [N_INGRESS-1:0];
    logic [CNT_W-1:0] wr_cap [N_INGRESS-1:0];
    logic [3:0] arqos_cfg [N_INGRESS-1:0];
    logic [3:0] awqos_cfg [N_INGRESS-1:0];

    //Perf counter outputs
    logic [CNT_W-1:0] status_flags;
    logic [1:0] curr_ar_winner, curr_aw_winner;

    logic [CNT_W-1:0] issued_rd_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] issued_wr_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] comp_rd_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] comp_wr_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] byte_rd_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] byte_wr_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] stall_arb_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] stall_admit_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] lat_sum [N_INGRESS-1:0];
    logic [CNT_W-1:0] max_latency [N_INGRESS-1:0];
    logic [CNT_W-1:0] global_cycle_lo;
    logic [CNT_W-1:0] global_cycle_hi;

    //Registered synchronous reset: local, replicable driver for ~3k flops
    (* max_fanout = 200 *) logic rst_n_q = 1'b0;
    always_ff @(posedge aclk) rst_n_q <= aresetn;

    //Internal side of the egress register slices
    logic [ID_W-1:0]     int_awid;   logic [ADDR_W-1:0] int_awaddr; logic [7:0] int_awlen;
    logic [2:0]          int_awsize; logic [1:0]        int_awburst; logic [3:0] int_awqos;
    logic                int_awvalid, int_awready;
    logic [ID_W-1:0]     int_arid;   logic [ADDR_W-1:0] int_araddr; logic [7:0] int_arlen;
    logic [2:0]          int_arsize; logic [1:0]        int_arburst; logic [3:0] int_arqos;
    logic                int_arvalid, int_arready;
    logic [DATA_W-1:0]   int_wdata;  logic [DATA_W/8-1:0] int_wstrb; logic int_wlast;
    logic                int_wvalid, int_wready;
    logic [ID_W-1:0]     int_bid;    logic [1:0] int_bresp;
    logic                int_bvalid, int_bready;
    logic [ID_W-1:0]     int_rid;    logic [DATA_W-1:0] int_rdata; logic [1:0] int_rresp;
    logic                int_rlast, int_rvalid, int_rready;

    //Stats pipeline: perf counters see every event one cycle late
    logic [N_INGRESS-1:0] rd_issue_q, wr_issue_q, rd_done_q, wr_done_q;
    logic [N_INGRESS-1:0] stall_arb_q, stall_admit_q;
    logic [LAT_W-1:0]     rd_latency_sample_q [N_INGRESS-1:0];
    logic [LAT_W-1:0]     wr_latency_sample_q [N_INGRESS-1:0];
    logic [7:0]           rd_done_len_q [N_INGRESS-1:0];
    logic [7:0]           wr_done_len_q [N_INGRESS-1:0];

    //Egress-side request record: the scoreboard's tables are written from the
    //m_axi_out AR/AW handshake (registered once), so the latency timer starts
    //on the bus, not when the request enters the slice
    logic [1:0]           m_ar_src, m_aw_src;     //source port, carried through the AR/AW slices
    logic                 ar_bus_hs_q, aw_bus_hs_q;
    logic [1:0]           ar_bus_src_q, aw_bus_src_q;
    logic [ID_W-1:0]      ar_bus_id_q, aw_bus_id_q;
    logic [7:0]           ar_bus_len_q, aw_bus_len_q;

    //Arbiter events
    logic [N_INGRESS-1:0] stall_arb_event;
    logic [N_INGRESS-1:0] stall_admit_event;

    always_comb begin
        for (int i = 0; i < N_INGRESS; i++) begin
            stall_arb_event[i]   = ar_req_valid[i] && (!ar_grant_valid || ar_grant_idx != i)
                                 || aw_req_valid[i] && (!aw_grant_valid || aw_grant_idx != i);
            stall_admit_event[i] = (ar_grant_valid && ar_grant_idx == i && !ar_admit_ok)
                                 || (aw_grant_valid && aw_grant_idx == i && !aw_admit_ok);
        end
    end

    //Issue events
    logic [N_INGRESS-1:0] rd_issue;
    logic [N_INGRESS-1:0] wr_issue;

    always_comb begin
        rd_issue = '0;
        wr_issue = '0;
        if (ar_issue) rd_issue[ar_issue_idx] = 1'b1;
        if (aw_issue) wr_issue[aw_issue_idx] = 1'b1;
    end

    //actual issue events
    assign aw_issue     = int_awvalid && int_awready;   //issue = accepted by egress slice
    assign ar_issue     = int_arvalid && int_arready;
    assign aw_issue_idx = aw_grant_idx;
    assign ar_issue_idx = ar_grant_idx;
    assign aw_issue_len = aw_grant_meta.len;


    //Global cycle counters
    (* DONT_TOUCH = "TRUE" *) logic [63:0] global_cycle;
    always_ff @(posedge aclk) begin
        if (!rst_n_q) global_cycle <= '0;
        else global_cycle <= global_cycle + 1;
    end

    assign global_cycle_lo = global_cycle[31:0];
    assign global_cycle_hi = global_cycle[63:32];

    assign status_flags = '0; //TIED TO ZERO FOR NOWWWWWWWWWW
    //=============================================================================================

    assign curr_ar_winner = ar_grant_idx;
    assign curr_aw_winner = aw_grant_idx;

    /*
    // CSR gated signals
    assign m_axi_out_arvalid = ar_grant_valid && ar_admit_ok && ctrl_enable;
    assign m_axi_out_awvalid = aw_grant_valid && aw_admit_ok && ctrl_enable;*/

    //internal reset -  combines hard reset with soft reset
    logic internal_resetn;
    assign internal_resetn = rst_n_q && !ctrl_soft_reset;

    //experiment window control
    logic exp_active;
    always_ff @(posedge aclk) begin
        if (!rst_n_q)            exp_active <= 1'b1;  // default active for backward compat
        else if (ctrl_exp_start) exp_active <= 1'b1;
        else if (ctrl_exp_stop)  exp_active <= 1'b0;
    end

    // ---- Ingress buffering: captures AW/AR/W per port ----
    generate
        for(genvar i=0; i < N_INGRESS; i = i+1) begin : atm_ingress_port_inst
            atm_ingress_port #(.PORT_ID(i)) inst(
                .aclk(aclk),
                .aresetn(rst_n_q),
                .aw_req_taken(aw_req_taken[i]),
                .ar_req_taken(ar_req_taken[i]),
                .w_pop(w_pop[i]),
                .aw_req_valid(aw_req_valid[i]),
                .aw_req_meta(aw_req_meta[i]),
                .ar_req_valid(ar_req_valid[i]),
                .ar_req_meta(ar_req_meta[i]),
                .w_fifo_valid(w_fifo_valid[i]),
                .w_fifo_data(w_fifo_data[i]),
                .w_fifo_strb(w_fifo_strb[i]),
                .w_fifo_last(w_fifo_last[i]),
                .s_axi_inX_awid(s_axi_in_awid[i]),
                .s_axi_inX_awaddr(s_axi_in_awaddr[i]),
                .s_axi_inX_awlen(s_axi_in_awlen[i]),
                .s_axi_inX_awsize(s_axi_in_awsize[i]),
                .s_axi_inX_awburst(s_axi_in_awburst[i]),
                .s_axi_inX_awqos(s_axi_in_awqos[i]),
                .s_axi_inX_awvalid(s_axi_in_awvalid[i]),
                .s_axi_inX_awready(s_axi_in_awready[i]),
                .s_axi_inX_wdata(s_axi_in_wdata[i]),
                .s_axi_inX_wstrb(s_axi_in_wstrb[i]),
                .s_axi_inX_wlast(s_axi_in_wlast[i]),
                .s_axi_inX_wvalid(s_axi_in_wvalid[i]),
                .s_axi_inX_wready(s_axi_in_wready[i]),
                .s_axi_inX_arid(s_axi_in_arid[i]),
                .s_axi_inX_araddr(s_axi_in_araddr[i]),
                .s_axi_inX_arlen(s_axi_in_arlen[i]),
                .s_axi_inX_arsize(s_axi_in_arsize[i]),
                .s_axi_inX_arburst(s_axi_in_arburst[i]),
                .s_axi_inX_arqos(s_axi_in_arqos[i]),
                .s_axi_inX_arvalid(s_axi_in_arvalid[i]),
                .s_axi_inX_arready(s_axi_in_arready[i])
                );
        end
    endgenerate

    // ---- Read address arbiter ----
    atm_ar_arbiter atm_ar_arbiter_inst(
        .aclk(aclk),
        .aresetn(rst_n_q),
        .ar_mode(ar_mode),
        .priority_cfg(priority_cfg),
        .enable_mask(ingress_enable_mask),
        .aging_thresh(aging_thresh),
        .grant_taken(ar_issue),
        .ar_req_valid(ar_req_valid),
        .ar_req_meta(ar_req_meta),
        .ar_grant_valid(ar_grant_valid),
        .ar_grant_idx(ar_grant_idx),
        .ar_grant_meta(ar_grant_meta)
        );

    // ---- Write address arbiter ----
    atm_aw_arbiter atm_aw_arbiter_inst(
        .aclk(aclk),
        .aresetn(rst_n_q),
        .aw_mode(aw_mode),
        .priority_cfg(priority_cfg),
        .enable_mask(ingress_enable_mask),
        .aging_thresh(aging_thresh),
        .grant_taken(aw_issue),
        .aw_req_valid(aw_req_valid),
        .aw_req_meta(aw_req_meta),
        .aw_grant_valid(aw_grant_valid),
        .aw_grant_idx(aw_grant_idx),
        .aw_grant_meta(aw_grant_meta)
        );

    // ---- Per-port outstanding admission control ----
    atm_admission_ctrl atm_admission_ctrl_inst(
        .aclk(aclk),
        .aresetn(internal_resetn),
        .aw_grant_valid(aw_grant_valid), //unused in module but left for future flexibility
        .aw_issue(aw_issue),
        .aw_grant_idx(aw_grant_idx),
        .ar_grant_valid(ar_grant_valid), //unused in module but left for future flexibility
        .ar_issue(ar_issue),
        .ar_grant_idx(ar_grant_idx),
        .wr_done(wr_done_pulse),
        .rd_done(rd_done_pulse),
        .wr_cap(wr_cap),
        .rd_cap(rd_cap),
        .ar_admit_ok(ar_admit_ok),
        .aw_admit_ok(aw_admit_ok),
        .rd_outstanding(rd_outstanding),
        .wr_outstanding(wr_outstanding)
        );

    // ---- QoS pass-through or override ----
    atm_qos_mapper atm_qos_mapper_inst(
        .qos_override_en(qos_override_en),
        .aw_grant_idx(aw_grant_idx),
        .aw_grant_meta(aw_grant_meta),
        .awqos_values(awqos_cfg),
        .ar_grant_idx(ar_grant_idx),
        .ar_grant_meta(ar_grant_meta),
        .arqos_values(arqos_cfg),
        .mapped_awqos(mapped_awqos),
        .mapped_arqos(mapped_arqos)
    );

    // ---- Egress AW/AR mux and taken decode ----
    atm_egress_mux atm_egress_mux_inst(
        .ctrl_enable(ctrl_enable),
        .aw_admit_ok(aw_admit_ok),
        .aw_grant_valid(aw_grant_valid),
        .aw_grant_meta(aw_grant_meta),
        .mapped_awqos(mapped_awqos),
        .ar_admit_ok(ar_admit_ok),
        .ar_grant_valid(ar_grant_valid),
        .ar_grant_meta(ar_grant_meta),
        .mapped_arqos(mapped_arqos),
        .wsteer_ready(wsteer_ready),
        .aw_req_taken(aw_req_taken),
        .ar_req_taken(ar_req_taken),
        .m_axi_out_awid(int_awid),
        .m_axi_out_awaddr(int_awaddr),
        .m_axi_out_awlen(int_awlen),
        .m_axi_out_awsize(int_awsize),
        .m_axi_out_awburst(int_awburst),
        .m_axi_out_awqos(int_awqos),
        .m_axi_out_awvalid(int_awvalid),
        .m_axi_out_awready(int_awready),
        .m_axi_out_arid(int_arid),
        .m_axi_out_araddr(int_araddr),
        .m_axi_out_arlen(int_arlen),
        .m_axi_out_arsize(int_arsize),
        .m_axi_out_arburst(int_arburst),
        .m_axi_out_arqos(int_arqos),
        .m_axi_out_arvalid(int_arvalid),
        .m_axi_out_arready(int_arready)
    );

    // ---- W-channel burst steering ----
    atm_wdata_steer atm_wdata_steer_inst(
        .aclk(aclk),
        .aresetn(internal_resetn),
        .aw_issue(aw_issue),
        .aw_issue_idx(aw_issue_idx),
        .aw_issue_len(aw_issue_len),
        .w_fifo_valid(w_fifo_valid),
        .w_fifo_data(w_fifo_data),
        .w_fifo_strb(w_fifo_strb),
        .w_fifo_last(w_fifo_last),
        .m_axi_out_wdata(int_wdata),
        .m_axi_out_wstrb(int_wstrb),
        .m_axi_out_wlast(int_wlast),
        .m_axi_out_wvalid(int_wvalid),
        .m_axi_out_wready(int_wready),
        .w_pop(w_pop),
        .wsteer_ready(wsteer_ready)
    );

    // ---- Response routing and completion tracking ----
    atm_resp_scoreboard atm_resp_scoreboard_inst(
        .aclk(aclk),
        .aresetn(rst_n_q),
        .ar_issue(ar_bus_hs_q),        //recorded from the egress handshake
        .ar_issue_idx(ar_bus_src_q),
        .ar_issue_id(ar_bus_id_q),
        .ar_issue_len(ar_bus_len_q),
        .aw_issue(aw_bus_hs_q),
        .aw_issue_idx(aw_bus_src_q),
        .aw_issue_id(aw_bus_id_q),
        .aw_issue_len(aw_bus_len_q),
        .rd_done_pulse(rd_done_pulse),
        .wr_done_pulse(wr_done_pulse),
        .rd_latency_sample(rd_latency_sample),
        .wr_latency_sample(wr_latency_sample),
        .rd_done_len(rd_done_len),
        .wr_done_len(wr_done_len),
        .m_axi_out_bid(int_bid),
        .m_axi_out_bresp(int_bresp),
        .m_axi_out_bvalid(int_bvalid),
        .m_axi_out_bready(int_bready),
        .m_axi_out_rid(int_rid),
        .m_axi_out_rdata(int_rdata),
        .m_axi_out_rresp(int_rresp),
        .m_axi_out_rlast(int_rlast),
        .m_axi_out_rvalid(int_rvalid),
        .m_axi_out_rready(int_rready),
        .s_axi_in_bid(s_axi_in_bid),
        .s_axi_in_bresp(s_axi_in_bresp),
        .s_axi_in_bvalid(s_axi_in_bvalid),
        .s_axi_in_bready(s_axi_in_bready),
        .s_axi_in_rid(s_axi_in_rid),
        .s_axi_in_rdata(s_axi_in_rdata),
        .s_axi_in_rresp(s_axi_in_rresp),
        .s_axi_in_rlast(s_axi_in_rlast),
        .s_axi_in_rvalid(s_axi_in_rvalid),
        .s_axi_in_rready(s_axi_in_rready)
    );

    // ---- Egress register slices: every m_axi_out signal is driven from / captured into a flop ----
    atm_reg_slice #(.W(2+ID_W+ADDR_W+8+3+2+4)) aw_slice (
        .aclk(aclk),
        .aresetn(rst_n_q),
        .s_valid(int_awvalid),
        .s_ready(int_awready),
        .s_data({aw_issue_idx, int_awid, int_awaddr, int_awlen, int_awsize, int_awburst, int_awqos}),
        .m_valid(m_axi_out_awvalid),
        .m_ready(m_axi_out_awready),
        .m_data({m_aw_src, m_axi_out_awid, m_axi_out_awaddr, m_axi_out_awlen, m_axi_out_awsize, m_axi_out_awburst, m_axi_out_awqos})
    );

    atm_reg_slice #(.W(2+ID_W+ADDR_W+8+3+2+4)) ar_slice (
        .aclk(aclk),
        .aresetn(rst_n_q),
        .s_valid(int_arvalid),
        .s_ready(int_arready),
        .s_data({ar_issue_idx, int_arid, int_araddr, int_arlen, int_arsize, int_arburst, int_arqos}),
        .m_valid(m_axi_out_arvalid),
        .m_ready(m_axi_out_arready),
        .m_data({m_ar_src, m_axi_out_arid, m_axi_out_araddr, m_axi_out_arlen, m_axi_out_arsize, m_axi_out_arburst, m_axi_out_arqos})
    );

    atm_reg_slice #(.W(DATA_W+DATA_W/8+1)) w_slice (
        .aclk(aclk),
        .aresetn(rst_n_q),
        .s_valid(int_wvalid),
        .s_ready(int_wready),
        .s_data({int_wdata, int_wstrb, int_wlast}),
        .m_valid(m_axi_out_wvalid),
        .m_ready(m_axi_out_wready),
        .m_data({m_axi_out_wdata, m_axi_out_wstrb, m_axi_out_wlast})
    );

    atm_reg_slice #(.W(ID_W+2)) b_slice (
        .aclk(aclk),
        .aresetn(rst_n_q),
        .s_valid(m_axi_out_bvalid),
        .s_ready(m_axi_out_bready),
        .s_data({m_axi_out_bid, m_axi_out_bresp}),
        .m_valid(int_bvalid),
        .m_ready(int_bready),
        .m_data({int_bid, int_bresp})
    );

    atm_reg_slice #(.W(ID_W+DATA_W+2+1)) r_slice (
        .aclk(aclk),
        .aresetn(rst_n_q),
        .s_valid(m_axi_out_rvalid),
        .s_ready(m_axi_out_rready),
        .s_data({m_axi_out_rid, m_axi_out_rdata, m_axi_out_rresp, m_axi_out_rlast}),
        .m_valid(int_rvalid),
        .m_ready(int_rready),
        .m_data({int_rid, int_rdata, int_rresp, int_rlast})
    );

    // ---- Egress handshake record for the scoreboard (one register stage) ----
    //Registering the handshake keeps m_axi_out_*ready off the LUTRAM write
    //enables. Still in time: a response can't reach the scoreboard lookup until
    //at least two cycles after the AR/AW handshake (bus + R/B slice).
    always_ff @(posedge aclk) begin
        if (!rst_n_q) begin
            ar_bus_hs_q <= 1'b0;
            aw_bus_hs_q <= 1'b0;
        end else begin
            ar_bus_hs_q <= m_axi_out_arvalid && m_axi_out_arready;
            aw_bus_hs_q <= m_axi_out_awvalid && m_axi_out_awready;
        end
    end

    always_ff @(posedge aclk) begin
        ar_bus_src_q <= m_ar_src;   ar_bus_id_q <= m_axi_out_arid;   ar_bus_len_q <= m_axi_out_arlen;
        aw_bus_src_q <= m_aw_src;   aw_bus_id_q <= m_axi_out_awid;   aw_bus_len_q <= m_axi_out_awlen;
    end

    // ---- Stats pipeline register (perf counters only; admission uses the unregistered done pulses) ----
    always_ff @(posedge aclk) begin
        if (!rst_n_q) begin
            rd_issue_q    <= '0;  wr_issue_q    <= '0;
            rd_done_q     <= '0;  wr_done_q     <= '0;
            stall_arb_q   <= '0;  stall_admit_q <= '0;
        end else begin
            rd_issue_q    <= rd_issue;         wr_issue_q    <= wr_issue;
            rd_done_q     <= rd_done_pulse;    wr_done_q     <= wr_done_pulse;
            stall_arb_q   <= stall_arb_event;  stall_admit_q <= stall_admit_event;
        end
    end

    always_ff @(posedge aclk) begin
        rd_latency_sample_q <= rd_latency_sample;
        wr_latency_sample_q <= wr_latency_sample;
        rd_done_len_q       <= rd_done_len;
        wr_done_len_q       <= wr_done_len;
    end

    // ---- Performance counter accumulation ----
    atm_perf_counters atm_perf_counters_inst(
        .aclk(aclk),
        .aresetn(rst_n_q),
        .exp_active(exp_active),
        .clear_counters(clear_counters),
        .rd_issue(rd_issue_q),
        .wr_issue(wr_issue_q),
        .rd_done_pulse(rd_done_q),
        .wr_done_pulse(wr_done_q),
        .stall_arb(stall_arb_q),
        .stall_admit(stall_admit_q),
        .rd_latency_sample(rd_latency_sample_q),
        .wr_latency_sample(wr_latency_sample_q),
        .rd_done_len(rd_done_len_q),
        .wr_done_len(wr_done_len_q),
        .issued_rd_count(issued_rd_count),
        .issued_wr_count(issued_wr_count),
        .comp_rd_count(comp_rd_count),
        .comp_wr_count(comp_wr_count),
        .byte_rd_count(byte_rd_count),
        .byte_wr_count(byte_wr_count),
        .stall_arb_count(stall_arb_count),
        .stall_admit_count(stall_admit_count),
        .lat_sum(lat_sum),
        .max_latency(max_latency),
        .lat_bin0(lat_bin0),
        .lat_bin1(lat_bin1),
        .lat_bin2(lat_bin2),
        .lat_bin3(lat_bin3)
    );

    // ---- Software control and status register bank ----
    atm_axil_csr atm_axil_csr_inst(
        .aclk(aclk),
        .aresetn(rst_n_q),
        .ctrl_enable(ctrl_enable),
        .ctrl_soft_reset(ctrl_soft_reset),
        .ctrl_exp_start(ctrl_exp_start),
        .ctrl_exp_stop(ctrl_exp_stop),
        .ar_mode(ar_mode),
        .aw_mode(aw_mode),
        .ingress_enable_mask(ingress_enable_mask),
        .priority_cfg(priority_cfg),
        .qos_override_en(qos_override_en),
        .aging_thresh(aging_thresh),
        .rd_cap(rd_cap),
        .wr_cap(wr_cap),
        .arqos_cfg(arqos_cfg),
        .awqos_cfg(awqos_cfg),
        .clear_counters(clear_counters),
        .latch_snapshot(latch_snapshot),
        .status_flags(status_flags),
        .rd_outstanding(rd_outstanding),
        .wr_outstanding(wr_outstanding),
        .curr_ar_winner(curr_ar_winner),
        .curr_aw_winner(curr_aw_winner),
        .issued_rd_count(issued_rd_count),
        .issued_wr_count(issued_wr_count),
        .comp_rd_count(comp_rd_count),
        .comp_wr_count(comp_wr_count),
        .byte_rd_count(byte_rd_count),
        .byte_wr_count(byte_wr_count),
        .stall_arb(stall_arb_count),
        .stall_admit(stall_admit_count),
        .lat_sum(lat_sum),
        .max_latency(max_latency),
        .global_cycle_lo(global_cycle_lo),
        .global_cycle_hi(global_cycle_hi),
        .lat_bin0(lat_bin0),
        .lat_bin1(lat_bin1),
        .lat_bin2(lat_bin2),
        .lat_bin3(lat_bin3),
        .s_axil_ctrl_awaddr(s_axil_ctrl_awaddr),
        .s_axil_ctrl_awvalid(s_axil_ctrl_awvalid),
        .s_axil_ctrl_awready(s_axil_ctrl_awready),
        .s_axil_ctrl_wdata(s_axil_ctrl_wdata),
        .s_axil_ctrl_wstrb(s_axil_ctrl_wstrb),
        .s_axil_ctrl_wvalid(s_axil_ctrl_wvalid),
        .s_axil_ctrl_wready(s_axil_ctrl_wready),
        .s_axil_ctrl_bresp(s_axil_ctrl_bresp),
        .s_axil_ctrl_bvalid(s_axil_ctrl_bvalid),
        .s_axil_ctrl_bready(s_axil_ctrl_bready),
        .s_axil_ctrl_araddr(s_axil_ctrl_araddr),
        .s_axil_ctrl_arvalid(s_axil_ctrl_arvalid),
        .s_axil_ctrl_arready(s_axil_ctrl_arready),
        .s_axil_ctrl_rdata(s_axil_ctrl_rdata),
        .s_axil_ctrl_rresp(s_axil_ctrl_rresp),
        .s_axil_ctrl_rvalid(s_axil_ctrl_rvalid),
        .s_axil_ctrl_rready(s_axil_ctrl_rready)
    );

endmodule
