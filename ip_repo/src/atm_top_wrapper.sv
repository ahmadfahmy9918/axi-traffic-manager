`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Engineer: Ahmad Fahmy
// Design Name: AXI Traffic Manager
// Module Name: atm_vivado_wrapper
// Project Name: axi_traffic_manager
// Target Devices: Zybo z7-20
// Description: Flattening wrapper for Vivado IP Integrator. Exposes 3 individual
//              AXI4 slave ports, 1 AXI4 master port, and 1 AXI-Lite slave port
//              with standard naming for automatic bus interface inference.
//              Parameter defaults are hardcoded integers (not package refs)
//              for IP Packager compatibility.
//////////////////////////////////////////////////////////////////////////////////

module atm_top_wrapper #(
    parameter integer ID_W        = 6,
    parameter integer ADDR_W      = 32,
    parameter integer DATA_W      = 64,
    parameter integer AXIL_ADDR_W = 12
)(
    input  wire aclk,
    input  wire aresetn,

    // ---- Ingress 0: AXI4 Slave ----
    input  wire [ID_W-1:0]      s_axi_in0_awid,
    input  wire [ADDR_W-1:0]    s_axi_in0_awaddr,
    input  wire [7:0]           s_axi_in0_awlen,
    input  wire [2:0]           s_axi_in0_awsize,
    input  wire [1:0]           s_axi_in0_awburst,
    input  wire [3:0]           s_axi_in0_awqos,
    input  wire                 s_axi_in0_awvalid,
    output wire                 s_axi_in0_awready,
    input  wire [DATA_W-1:0]    s_axi_in0_wdata,
    input  wire [DATA_W/8-1:0]  s_axi_in0_wstrb,
    input  wire                 s_axi_in0_wlast,
    input  wire                 s_axi_in0_wvalid,
    output wire                 s_axi_in0_wready,
    output wire [ID_W-1:0]      s_axi_in0_bid,
    output wire [1:0]           s_axi_in0_bresp,
    output wire                 s_axi_in0_bvalid,
    input  wire                 s_axi_in0_bready,
    input  wire [ID_W-1:0]      s_axi_in0_arid,
    input  wire [ADDR_W-1:0]    s_axi_in0_araddr,
    input  wire [7:0]           s_axi_in0_arlen,
    input  wire [2:0]           s_axi_in0_arsize,
    input  wire [1:0]           s_axi_in0_arburst,
    input  wire [3:0]           s_axi_in0_arqos,
    input  wire                 s_axi_in0_arvalid,
    output wire                 s_axi_in0_arready,
    output wire [ID_W-1:0]      s_axi_in0_rid,
    output wire [DATA_W-1:0]    s_axi_in0_rdata,
    output wire [1:0]           s_axi_in0_rresp,
    output wire                 s_axi_in0_rlast,
    output wire                 s_axi_in0_rvalid,
    input  wire                 s_axi_in0_rready,

    // ---- Ingress 1: AXI4 Slave ----
    input  wire [ID_W-1:0]      s_axi_in1_awid,
    input  wire [ADDR_W-1:0]    s_axi_in1_awaddr,
    input  wire [7:0]           s_axi_in1_awlen,
    input  wire [2:0]           s_axi_in1_awsize,
    input  wire [1:0]           s_axi_in1_awburst,
    input  wire [3:0]           s_axi_in1_awqos,
    input  wire                 s_axi_in1_awvalid,
    output wire                 s_axi_in1_awready,
    input  wire [DATA_W-1:0]    s_axi_in1_wdata,
    input  wire [DATA_W/8-1:0]  s_axi_in1_wstrb,
    input  wire                 s_axi_in1_wlast,
    input  wire                 s_axi_in1_wvalid,
    output wire                 s_axi_in1_wready,
    output wire [ID_W-1:0]      s_axi_in1_bid,
    output wire [1:0]           s_axi_in1_bresp,
    output wire                 s_axi_in1_bvalid,
    input  wire                 s_axi_in1_bready,
    input  wire [ID_W-1:0]      s_axi_in1_arid,
    input  wire [ADDR_W-1:0]    s_axi_in1_araddr,
    input  wire [7:0]           s_axi_in1_arlen,
    input  wire [2:0]           s_axi_in1_arsize,
    input  wire [1:0]           s_axi_in1_arburst,
    input  wire [3:0]           s_axi_in1_arqos,
    input  wire                 s_axi_in1_arvalid,
    output wire                 s_axi_in1_arready,
    output wire [ID_W-1:0]      s_axi_in1_rid,
    output wire [DATA_W-1:0]    s_axi_in1_rdata,
    output wire [1:0]           s_axi_in1_rresp,
    output wire                 s_axi_in1_rlast,
    output wire                 s_axi_in1_rvalid,
    input  wire                 s_axi_in1_rready,

    // ---- Ingress 2: AXI4 Slave ----
    input  wire [ID_W-1:0]      s_axi_in2_awid,
    input  wire [ADDR_W-1:0]    s_axi_in2_awaddr,
    input  wire [7:0]           s_axi_in2_awlen,
    input  wire [2:0]           s_axi_in2_awsize,
    input  wire [1:0]           s_axi_in2_awburst,
    input  wire [3:0]           s_axi_in2_awqos,
    input  wire                 s_axi_in2_awvalid,
    output wire                 s_axi_in2_awready,
    input  wire [DATA_W-1:0]    s_axi_in2_wdata,
    input  wire [DATA_W/8-1:0]  s_axi_in2_wstrb,
    input  wire                 s_axi_in2_wlast,
    input  wire                 s_axi_in2_wvalid,
    output wire                 s_axi_in2_wready,
    output wire [ID_W-1:0]      s_axi_in2_bid,
    output wire [1:0]           s_axi_in2_bresp,
    output wire                 s_axi_in2_bvalid,
    input  wire                 s_axi_in2_bready,
    input  wire [ID_W-1:0]      s_axi_in2_arid,
    input  wire [ADDR_W-1:0]    s_axi_in2_araddr,
    input  wire [7:0]           s_axi_in2_arlen,
    input  wire [2:0]           s_axi_in2_arsize,
    input  wire [1:0]           s_axi_in2_arburst,
    input  wire [3:0]           s_axi_in2_arqos,
    input  wire                 s_axi_in2_arvalid,
    output wire                 s_axi_in2_arready,
    output wire [ID_W-1:0]      s_axi_in2_rid,
    output wire [DATA_W-1:0]    s_axi_in2_rdata,
    output wire [1:0]           s_axi_in2_rresp,
    output wire                 s_axi_in2_rlast,
    output wire                 s_axi_in2_rvalid,
    input  wire                 s_axi_in2_rready,

    // ---- Egress: AXI4 Master ----
    output wire [ID_W-1:0]      m_axi_out_awid,
    output wire [ADDR_W-1:0]    m_axi_out_awaddr,
    output wire [7:0]           m_axi_out_awlen,
    output wire [2:0]           m_axi_out_awsize,
    output wire [1:0]           m_axi_out_awburst,
    output wire [3:0]           m_axi_out_awqos,
    output wire                 m_axi_out_awvalid,
    input  wire                 m_axi_out_awready,
    output wire [DATA_W-1:0]    m_axi_out_wdata,
    output wire [DATA_W/8-1:0]  m_axi_out_wstrb,
    output wire                 m_axi_out_wlast,
    output wire                 m_axi_out_wvalid,
    input  wire                 m_axi_out_wready,
    input  wire [ID_W-1:0]      m_axi_out_bid,
    input  wire [1:0]           m_axi_out_bresp,
    input  wire                 m_axi_out_bvalid,
    output wire                 m_axi_out_bready,
    output wire [ID_W-1:0]      m_axi_out_arid,
    output wire [ADDR_W-1:0]    m_axi_out_araddr,
    output wire [7:0]           m_axi_out_arlen,
    output wire [2:0]           m_axi_out_arsize,
    output wire [1:0]           m_axi_out_arburst,
    output wire [3:0]           m_axi_out_arqos,
    output wire                 m_axi_out_arvalid,
    input  wire                 m_axi_out_arready,
    input  wire [ID_W-1:0]      m_axi_out_rid,
    input  wire [DATA_W-1:0]    m_axi_out_rdata,
    input  wire [1:0]           m_axi_out_rresp,
    input  wire                 m_axi_out_rlast,
    input  wire                 m_axi_out_rvalid,
    output wire                 m_axi_out_rready,

    // ---- AXI-Lite Control: Slave ----
    input  wire [AXIL_ADDR_W-1:0] s_axil_ctrl_awaddr,
    input  wire                   s_axil_ctrl_awvalid,
    output wire                   s_axil_ctrl_awready,
    input  wire [31:0]            s_axil_ctrl_wdata,
    input  wire [3:0]             s_axil_ctrl_wstrb,
    input  wire                   s_axil_ctrl_wvalid,
    output wire                   s_axil_ctrl_wready,
    output wire [1:0]             s_axil_ctrl_bresp,
    output wire                   s_axil_ctrl_bvalid,
    input  wire                   s_axil_ctrl_bready,
    input  wire [AXIL_ADDR_W-1:0] s_axil_ctrl_araddr,
    input  wire                   s_axil_ctrl_arvalid,
    output wire                   s_axil_ctrl_arready,
    output wire [31:0]            s_axil_ctrl_rdata,
    output wire [1:0]             s_axil_ctrl_rresp,
    output wire                   s_axil_ctrl_rvalid,
    input  wire                   s_axil_ctrl_rready
);

    localparam integer N = 3;

    // Pack flat ports into arrays for inner module
    wire [N-1:0][ID_W-1:0]      s_awid;
    wire [N-1:0][ADDR_W-1:0]    s_awaddr;
    wire [N-1:0][7:0]           s_awlen;
    wire [N-1:0][2:0]           s_awsize;
    wire [N-1:0][1:0]           s_awburst;
    wire [N-1:0][3:0]           s_awqos;
    wire [N-1:0]                s_awvalid;
    wire [N-1:0]                s_awready;
    wire [N-1:0][DATA_W-1:0]    s_wdata;
    wire [N-1:0][DATA_W/8-1:0]  s_wstrb;
    wire [N-1:0]                s_wlast;
    wire [N-1:0]                s_wvalid;
    wire [N-1:0]                s_wready;
    wire [N-1:0][ID_W-1:0]      s_bid;
    wire [N-1:0][1:0]           s_bresp;
    wire [N-1:0]                s_bvalid;
    wire [N-1:0]                s_bready;
    wire [N-1:0][ID_W-1:0]      s_arid;
    wire [N-1:0][ADDR_W-1:0]    s_araddr;
    wire [N-1:0][7:0]           s_arlen;
    wire [N-1:0][2:0]           s_arsize;
    wire [N-1:0][1:0]           s_arburst;
    wire [N-1:0][3:0]           s_arqos;
    wire [N-1:0]                s_arvalid;
    wire [N-1:0]                s_arready;
    wire [N-1:0][ID_W-1:0]      s_rid;
    wire [N-1:0][DATA_W-1:0]    s_rdata;
    wire [N-1:0][1:0]           s_rresp;
    wire [N-1:0]                s_rlast;
    wire [N-1:0]                s_rvalid;
    wire [N-1:0]                s_rready;

    // ---- Port 0 ----
    assign s_awid[0]=s_axi_in0_awid;     assign s_awaddr[0]=s_axi_in0_awaddr;
    assign s_awlen[0]=s_axi_in0_awlen;   assign s_awsize[0]=s_axi_in0_awsize;
    assign s_awburst[0]=s_axi_in0_awburst; assign s_awqos[0]=s_axi_in0_awqos;
    assign s_awvalid[0]=s_axi_in0_awvalid; assign s_axi_in0_awready=s_awready[0];
    assign s_wdata[0]=s_axi_in0_wdata;   assign s_wstrb[0]=s_axi_in0_wstrb;
    assign s_wlast[0]=s_axi_in0_wlast;   assign s_wvalid[0]=s_axi_in0_wvalid;
    assign s_axi_in0_wready=s_wready[0];
    assign s_axi_in0_bid=s_bid[0];       assign s_axi_in0_bresp=s_bresp[0];
    assign s_axi_in0_bvalid=s_bvalid[0]; assign s_bready[0]=s_axi_in0_bready;
    assign s_arid[0]=s_axi_in0_arid;     assign s_araddr[0]=s_axi_in0_araddr;
    assign s_arlen[0]=s_axi_in0_arlen;   assign s_arsize[0]=s_axi_in0_arsize;
    assign s_arburst[0]=s_axi_in0_arburst; assign s_arqos[0]=s_axi_in0_arqos;
    assign s_arvalid[0]=s_axi_in0_arvalid; assign s_axi_in0_arready=s_arready[0];
    assign s_axi_in0_rid=s_rid[0];       assign s_axi_in0_rdata=s_rdata[0];
    assign s_axi_in0_rresp=s_rresp[0];   assign s_axi_in0_rlast=s_rlast[0];
    assign s_axi_in0_rvalid=s_rvalid[0]; assign s_rready[0]=s_axi_in0_rready;

    // ---- Port 1 ----
    assign s_awid[1]=s_axi_in1_awid;     assign s_awaddr[1]=s_axi_in1_awaddr;
    assign s_awlen[1]=s_axi_in1_awlen;   assign s_awsize[1]=s_axi_in1_awsize;
    assign s_awburst[1]=s_axi_in1_awburst; assign s_awqos[1]=s_axi_in1_awqos;
    assign s_awvalid[1]=s_axi_in1_awvalid; assign s_axi_in1_awready=s_awready[1];
    assign s_wdata[1]=s_axi_in1_wdata;   assign s_wstrb[1]=s_axi_in1_wstrb;
    assign s_wlast[1]=s_axi_in1_wlast;   assign s_wvalid[1]=s_axi_in1_wvalid;
    assign s_axi_in1_wready=s_wready[1];
    assign s_axi_in1_bid=s_bid[1];       assign s_axi_in1_bresp=s_bresp[1];
    assign s_axi_in1_bvalid=s_bvalid[1]; assign s_bready[1]=s_axi_in1_bready;
    assign s_arid[1]=s_axi_in1_arid;     assign s_araddr[1]=s_axi_in1_araddr;
    assign s_arlen[1]=s_axi_in1_arlen;   assign s_arsize[1]=s_axi_in1_arsize;
    assign s_arburst[1]=s_axi_in1_arburst; assign s_arqos[1]=s_axi_in1_arqos;
    assign s_arvalid[1]=s_axi_in1_arvalid; assign s_axi_in1_arready=s_arready[1];
    assign s_axi_in1_rid=s_rid[1];       assign s_axi_in1_rdata=s_rdata[1];
    assign s_axi_in1_rresp=s_rresp[1];   assign s_axi_in1_rlast=s_rlast[1];
    assign s_axi_in1_rvalid=s_rvalid[1]; assign s_rready[1]=s_axi_in1_rready;

    // ---- Port 2 ----
    assign s_awid[2]=s_axi_in2_awid;     assign s_awaddr[2]=s_axi_in2_awaddr;
    assign s_awlen[2]=s_axi_in2_awlen;   assign s_awsize[2]=s_axi_in2_awsize;
    assign s_awburst[2]=s_axi_in2_awburst; assign s_awqos[2]=s_axi_in2_awqos;
    assign s_awvalid[2]=s_axi_in2_awvalid; assign s_axi_in2_awready=s_awready[2];
    assign s_wdata[2]=s_axi_in2_wdata;   assign s_wstrb[2]=s_axi_in2_wstrb;
    assign s_wlast[2]=s_axi_in2_wlast;   assign s_wvalid[2]=s_axi_in2_wvalid;
    assign s_axi_in2_wready=s_wready[2];
    assign s_axi_in2_bid=s_bid[2];       assign s_axi_in2_bresp=s_bresp[2];
    assign s_axi_in2_bvalid=s_bvalid[2]; assign s_bready[2]=s_axi_in2_bready;
    assign s_arid[2]=s_axi_in2_arid;     assign s_araddr[2]=s_axi_in2_araddr;
    assign s_arlen[2]=s_axi_in2_arlen;   assign s_arsize[2]=s_axi_in2_arsize;
    assign s_arburst[2]=s_axi_in2_arburst; assign s_arqos[2]=s_axi_in2_arqos;
    assign s_arvalid[2]=s_axi_in2_arvalid; assign s_axi_in2_arready=s_arready[2];
    assign s_axi_in2_rid=s_rid[2];       assign s_axi_in2_rdata=s_rdata[2];
    assign s_axi_in2_rresp=s_rresp[2];   assign s_axi_in2_rlast=s_rlast[2];
    assign s_axi_in2_rvalid=s_rvalid[2]; assign s_rready[2]=s_axi_in2_rready;

    // ---- Inner core ----
    axi_traffic_manager_top core (
        .aclk              (aclk),
        .aresetn           (aresetn),
        .s_axi_in_awid     (s_awid),
        .s_axi_in_awaddr   (s_awaddr),
        .s_axi_in_awlen    (s_awlen),
        .s_axi_in_awsize   (s_awsize),
        .s_axi_in_awburst  (s_awburst),
        .s_axi_in_awqos    (s_awqos),
        .s_axi_in_awvalid  (s_awvalid),
        .s_axi_in_awready  (s_awready),
        .s_axi_in_wdata    (s_wdata),
        .s_axi_in_wstrb    (s_wstrb),
        .s_axi_in_wlast    (s_wlast),
        .s_axi_in_wvalid   (s_wvalid),
        .s_axi_in_wready   (s_wready),
        .s_axi_in_bid      (s_bid),
        .s_axi_in_bresp    (s_bresp),
        .s_axi_in_bvalid   (s_bvalid),
        .s_axi_in_bready   (s_bready),
        .s_axi_in_arid     (s_arid),
        .s_axi_in_araddr   (s_araddr),
        .s_axi_in_arlen    (s_arlen),
        .s_axi_in_arsize   (s_arsize),
        .s_axi_in_arburst  (s_arburst),
        .s_axi_in_arqos    (s_arqos),
        .s_axi_in_arvalid  (s_arvalid),
        .s_axi_in_arready  (s_arready),
        .s_axi_in_rid      (s_rid),
        .s_axi_in_rdata    (s_rdata),
        .s_axi_in_rresp    (s_rresp),
        .s_axi_in_rlast    (s_rlast),
        .s_axi_in_rvalid   (s_rvalid),
        .s_axi_in_rready   (s_rready),
        .m_axi_out_awid    (m_axi_out_awid),
        .m_axi_out_awaddr  (m_axi_out_awaddr),
        .m_axi_out_awlen   (m_axi_out_awlen),
        .m_axi_out_awsize  (m_axi_out_awsize),
        .m_axi_out_awburst (m_axi_out_awburst),
        .m_axi_out_awqos   (m_axi_out_awqos),
        .m_axi_out_awvalid (m_axi_out_awvalid),
        .m_axi_out_awready (m_axi_out_awready),
        .m_axi_out_wdata   (m_axi_out_wdata),
        .m_axi_out_wstrb   (m_axi_out_wstrb),
        .m_axi_out_wlast   (m_axi_out_wlast),
        .m_axi_out_wvalid  (m_axi_out_wvalid),
        .m_axi_out_wready  (m_axi_out_wready),
        .m_axi_out_bid     (m_axi_out_bid),
        .m_axi_out_bresp   (m_axi_out_bresp),
        .m_axi_out_bvalid  (m_axi_out_bvalid),
        .m_axi_out_bready  (m_axi_out_bready),
        .m_axi_out_arid    (m_axi_out_arid),
        .m_axi_out_araddr  (m_axi_out_araddr),
        .m_axi_out_arlen   (m_axi_out_arlen),
        .m_axi_out_arsize  (m_axi_out_arsize),
        .m_axi_out_arburst (m_axi_out_arburst),
        .m_axi_out_arqos   (m_axi_out_arqos),
        .m_axi_out_arvalid (m_axi_out_arvalid),
        .m_axi_out_arready (m_axi_out_arready),
        .m_axi_out_rid     (m_axi_out_rid),
        .m_axi_out_rdata   (m_axi_out_rdata),
        .m_axi_out_rresp   (m_axi_out_rresp),
        .m_axi_out_rlast   (m_axi_out_rlast),
        .m_axi_out_rvalid  (m_axi_out_rvalid),
        .m_axi_out_rready  (m_axi_out_rready),
        .s_axil_ctrl_awaddr  (s_axil_ctrl_awaddr),
        .s_axil_ctrl_awvalid (s_axil_ctrl_awvalid),
        .s_axil_ctrl_awready (s_axil_ctrl_awready),
        .s_axil_ctrl_wdata   (s_axil_ctrl_wdata),
        .s_axil_ctrl_wstrb   (s_axil_ctrl_wstrb),
        .s_axil_ctrl_wvalid  (s_axil_ctrl_wvalid),
        .s_axil_ctrl_wready  (s_axil_ctrl_wready),
        .s_axil_ctrl_bresp   (s_axil_ctrl_bresp),
        .s_axil_ctrl_bvalid  (s_axil_ctrl_bvalid),
        .s_axil_ctrl_bready  (s_axil_ctrl_bready),
        .s_axil_ctrl_araddr  (s_axil_ctrl_araddr),
        .s_axil_ctrl_arvalid (s_axil_ctrl_arvalid),
        .s_axil_ctrl_arready (s_axil_ctrl_arready),
        .s_axil_ctrl_rdata   (s_axil_ctrl_rdata),
        .s_axil_ctrl_rresp   (s_axil_ctrl_rresp),
        .s_axil_ctrl_rvalid  (s_axil_ctrl_rvalid),
        .s_axil_ctrl_rready  (s_axil_ctrl_rready)
    );

endmodule