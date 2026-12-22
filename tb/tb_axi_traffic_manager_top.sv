`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// tb_axi_traffic_manager_top -- directed system-level testbench.
//
// Timing convention: inputs are driven, and outputs checked, 1 ns after a rising
// edge. Monitors sample on the falling edge. Both are race-free in any simulator.
//
// Besides the original directed sequences, this checks:
//   - the egress register slices: +1 cycle on AR/AW, and AXI stability (once
//     VALID is high it stays high with an unchanged payload until READY) on
//     AW/AR/W, as concurrent assertions on every cycle of the run
//   - a stalled AR request keeps its address when a different port wins
//     arbitration in the meantime (the case the original design got wrong)
//   - R and B responses reach the issuing ingress port, and only that port
//   - the read-latency counters equal the bus latency (AR handshake to RLAST
//     handshake), even when the request first waits in the AR slice
//   - the fastest legal response (R in the cycle right after the AR handshake)
//     still finds its ID in the scoreboard, even when that ID used to belong to
//     a different port
//////////////////////////////////////////////////////////////////////////////////
import atm_pkg::*;
module tb_axi_traffic_manager_top;
    localparam int CLK_PERIOD  = 10;
    localparam int ID_W        = atm_pkg::ID_W;
    localparam int ADDR_W      = atm_pkg::ADDR_W;
    localparam int DATA_W      = atm_pkg::DATA_W;
    localparam int AXIL_ADDR_W = atm_pkg::AXIL_ADDR_W;
    localparam int N_INGRESS   = atm_pkg::N_INGRESS;
    logic aclk = 0;
    logic aresetn = 0;
    always #(CLK_PERIOD/2) aclk = ~aclk;
    // Ingress AXI
    logic [N_INGRESS-1:0][ID_W-1:0]    s_axi_in_awid;
    logic [N_INGRESS-1:0][ADDR_W-1:0]  s_axi_in_awaddr;
    logic [N_INGRESS-1:0][7:0]         s_axi_in_awlen;
    logic [N_INGRESS-1:0][2:0]         s_axi_in_awsize;
    logic [N_INGRESS-1:0][1:0]         s_axi_in_awburst;
    logic [N_INGRESS-1:0][3:0]         s_axi_in_awqos;
    logic [N_INGRESS-1:0]              s_axi_in_awvalid;
    logic [N_INGRESS-1:0]              s_axi_in_awready;
    logic [N_INGRESS-1:0][DATA_W-1:0]  s_axi_in_wdata;
    logic [N_INGRESS-1:0][DATA_W/8-1:0] s_axi_in_wstrb;
    logic [N_INGRESS-1:0]              s_axi_in_wlast;
    logic [N_INGRESS-1:0]              s_axi_in_wvalid;
    logic [N_INGRESS-1:0]              s_axi_in_wready;
    logic [N_INGRESS-1:0][ID_W-1:0]    s_axi_in_bid;
    logic [N_INGRESS-1:0][1:0]         s_axi_in_bresp;
    logic [N_INGRESS-1:0]              s_axi_in_bvalid;
    logic [N_INGRESS-1:0]              s_axi_in_bready;
    logic [N_INGRESS-1:0][ID_W-1:0]    s_axi_in_arid;
    logic [N_INGRESS-1:0][ADDR_W-1:0]  s_axi_in_araddr;
    logic [N_INGRESS-1:0][7:0]         s_axi_in_arlen;
    logic [N_INGRESS-1:0][2:0]         s_axi_in_arsize;
    logic [N_INGRESS-1:0][1:0]         s_axi_in_arburst;
    logic [N_INGRESS-1:0][3:0]         s_axi_in_arqos;
    logic [N_INGRESS-1:0]              s_axi_in_arvalid;
    logic [N_INGRESS-1:0]              s_axi_in_arready;
    logic [N_INGRESS-1:0][ID_W-1:0]    s_axi_in_rid;
    logic [N_INGRESS-1:0][DATA_W-1:0]  s_axi_in_rdata;
    logic [N_INGRESS-1:0][1:0]         s_axi_in_rresp;
    logic [N_INGRESS-1:0]              s_axi_in_rlast;
    logic [N_INGRESS-1:0]              s_axi_in_rvalid;
    logic [N_INGRESS-1:0]              s_axi_in_rready;
    // Egress AXI
    logic [ID_W-1:0] m_axi_out_awid, m_axi_out_arid, m_axi_out_bid, m_axi_out_rid;
    logic [ADDR_W-1:0] m_axi_out_awaddr, m_axi_out_araddr;
    logic [7:0] m_axi_out_awlen, m_axi_out_arlen;
    logic [2:0] m_axi_out_awsize, m_axi_out_arsize;
    logic [1:0] m_axi_out_awburst, m_axi_out_arburst;
    logic [3:0] m_axi_out_awqos, m_axi_out_arqos;
    logic m_axi_out_awvalid, m_axi_out_awready;
    logic [DATA_W-1:0] m_axi_out_wdata, m_axi_out_rdata;
    logic [DATA_W/8-1:0] m_axi_out_wstrb;
    logic m_axi_out_wlast, m_axi_out_wvalid, m_axi_out_wready;
    logic [1:0] m_axi_out_bresp, m_axi_out_rresp;
    logic m_axi_out_bvalid, m_axi_out_bready;
    logic m_axi_out_rlast, m_axi_out_rvalid, m_axi_out_rready;
    logic m_axi_out_arvalid, m_axi_out_arready;
    // AXI-Lite
    logic [AXIL_ADDR_W-1:0] s_axil_ctrl_awaddr, s_axil_ctrl_araddr;
    logic s_axil_ctrl_awvalid, s_axil_ctrl_awready;
    logic [31:0] s_axil_ctrl_wdata;
    logic [3:0] s_axil_ctrl_wstrb;
    logic s_axil_ctrl_wvalid, s_axil_ctrl_wready;
    logic [1:0] s_axil_ctrl_bresp, s_axil_ctrl_rresp;
    logic s_axil_ctrl_bvalid, s_axil_ctrl_bready;
    logic s_axil_ctrl_arvalid, s_axil_ctrl_arready;
    logic [31:0] s_axil_ctrl_rdata;
    logic s_axil_ctrl_rvalid, s_axil_ctrl_rready;
    int test_count = 0, pass_count = 0, fail_count = 0;
    logic [31:0] rd_data;
    logic [31:0] rd_data2;
    logic [31:0] rd_data3;
    logic [31:0] rd_data4;
    logic [31:0] bin_sum;
    axi_traffic_manager_top dut (.*);

    // ============================================================
    // Monitors (sample on the falling edge)
    // ============================================================
    int cyc = 0;                                 // cycle number
    int r_cnt [N_INGRESS];                       // R beats delivered per ingress port
    int b_cnt [N_INGRESS];                       // B responses delivered per ingress port
    logic [DATA_W-1:0] r_last_data [N_INGRESS];
    logic [ID_W-1:0]   r_last_id   [N_INGRESS];
    logic [ID_W-1:0]   b_last_id   [N_INGRESS];
    int ar_hs_cyc = 0, r_hs_cyc = 0;             // egress AR handshake / RLAST handshake cycles
    int ar_in_cyc = 0;                           // cycle the read entered the AR slice (= "issue")

    always @(negedge aclk) begin
        cyc++;
        if (aresetn) begin
            for (int i = 0; i < N_INGRESS; i++) begin
                if (s_axi_in_rvalid[i] && s_axi_in_rready[i]) begin
                    r_cnt[i]++; r_last_data[i] = s_axi_in_rdata[i]; r_last_id[i] = s_axi_in_rid[i];
                end
                if (s_axi_in_bvalid[i] && s_axi_in_bready[i]) begin
                    b_cnt[i]++; b_last_id[i] = s_axi_in_bid[i];
                end
            end
            if (m_axi_out_arvalid && m_axi_out_arready) ar_hs_cyc = cyc;
            if (dut.int_arvalid && dut.int_arready)     ar_in_cyc = cyc;
            if (m_axi_out_rvalid && m_axi_out_rready && m_axi_out_rlast) r_hs_cyc = cyc;
        end
    end

    // ============================================================
    // AXI stability assertions on the egress channels (AMBA AXI, A3.2.1):
    // once VALID is high it must stay high, with the same payload, until READY.
    // ============================================================
    int sva_fail = 0;
    function automatic void sva_failed(input string what);
        sva_fail++;
        $display("[FAIL] %s at t=%0t", what, $time);
    endfunction

    a_aw_stable: assert property (@(posedge aclk) disable iff (!aresetn)
        (m_axi_out_awvalid && !m_axi_out_awready) |=> (m_axi_out_awvalid &&
         $stable({m_axi_out_awid, m_axi_out_awaddr, m_axi_out_awlen, m_axi_out_awsize, m_axi_out_awburst, m_axi_out_awqos})))
        else sva_failed("AW VALID/payload changed while stalled");

    a_ar_stable: assert property (@(posedge aclk) disable iff (!aresetn)
        (m_axi_out_arvalid && !m_axi_out_arready) |=> (m_axi_out_arvalid &&
         $stable({m_axi_out_arid, m_axi_out_araddr, m_axi_out_arlen, m_axi_out_arsize, m_axi_out_arburst, m_axi_out_arqos})))
        else sva_failed("AR VALID/payload changed while stalled");

    a_w_stable: assert property (@(posedge aclk) disable iff (!aresetn)
        (m_axi_out_wvalid && !m_axi_out_wready) |=> (m_axi_out_wvalid &&
         $stable({m_axi_out_wdata, m_axi_out_wstrb, m_axi_out_wlast})))
        else sva_failed("W VALID/payload changed while stalled");
    task automatic check(input string name, input logic [63:0] got, input logic [63:0] exp);
        test_count++;
        if (got === exp) begin pass_count++; $display("[PASS] %s: got 0x%0h", name, got); end
        else begin fail_count++; $display("[FAIL] %s: got 0x%0h, expected 0x%0h", name, got, exp); end
    endtask
    task automatic check_nonzero(input string name, input logic [31:0] val);
        test_count++;
        if (val > 0 && val !== 'x) begin pass_count++; $display("[PASS] %s: got %0d", name, val); end
        else begin fail_count++; $display("[FAIL] %s: got %0d, expected > 0", name, val); end
    endtask
    // AXI-Lite write - proven pattern with extra settling
    task automatic axil_write(input logic [AXIL_ADDR_W-1:0] addr, input logic [31:0] data);
        @(posedge aclk); #1;
        s_axil_ctrl_awaddr  = addr;
        s_axil_ctrl_awvalid = 1;
        s_axil_ctrl_wdata   = data;
        s_axil_ctrl_wstrb   = 4'hF;
        s_axil_ctrl_wvalid  = 1;
        @(posedge aclk); #1; // AW+W captured
        s_axil_ctrl_awvalid = 0;
        s_axil_ctrl_wvalid  = 0;
        @(posedge aclk); #1; // write commit, bvalid rises
        s_axil_ctrl_bready  = 1;
        @(posedge aclk); #1; // bvalid+bready handshake
        s_axil_ctrl_bready  = 0;
        @(posedge aclk); #1; // settle
    endtask
    // AXI-Lite read - proven pattern with extra settling
    task automatic axil_read(input logic [AXIL_ADDR_W-1:0] addr, output logic [31:0] data);
        @(posedge aclk); #1;
        s_axil_ctrl_araddr  = addr;
        s_axil_ctrl_arvalid = 1;
        @(posedge aclk); #1; // AR captured, rdata+rvalid driven
        s_axil_ctrl_arvalid = 0;
        s_axil_ctrl_rready  = 1;
        @(posedge aclk); #1; // rvalid+rready handshake
        data = s_axil_ctrl_rdata;
        s_axil_ctrl_rready  = 0;
        @(posedge aclk); #1; // settle
    endtask
    initial begin
        // ---- Init ----
        s_axi_in_awid = '0; s_axi_in_awaddr = '0; s_axi_in_awlen = '0;
        s_axi_in_awsize = '0; s_axi_in_awburst = '0; s_axi_in_awqos = '0;
        s_axi_in_awvalid = '0;
        s_axi_in_wdata = '0; s_axi_in_wstrb = '0; s_axi_in_wlast = '0;
        s_axi_in_wvalid = '0;
        s_axi_in_bready = '1;
        s_axi_in_arid = '0; s_axi_in_araddr = '0; s_axi_in_arlen = '0;
        s_axi_in_arsize = '0; s_axi_in_arburst = '0; s_axi_in_arqos = '0;
        s_axi_in_arvalid = '0;
        s_axi_in_rready = '1;
        m_axi_out_awready = 0; m_axi_out_wready = 0; m_axi_out_arready = 0;
        m_axi_out_bid = '0; m_axi_out_bresp = '0; m_axi_out_bvalid = 0;
        m_axi_out_rid = '0; m_axi_out_rdata = '0; m_axi_out_rresp = '0;
        m_axi_out_rlast = 0; m_axi_out_rvalid = 0;
        s_axil_ctrl_awaddr = '0; s_axil_ctrl_awvalid = 0;
        s_axil_ctrl_wdata = '0; s_axil_ctrl_wstrb = '0; s_axil_ctrl_wvalid = 0;
        s_axil_ctrl_bready = 0;
        s_axil_ctrl_araddr = '0; s_axil_ctrl_arvalid = 0; s_axil_ctrl_rready = 0;
        aresetn = 0;
        repeat (10) @(posedge aclk);
        #1;
        aresetn = 1;
        repeat (5) @(posedge aclk);
        // ============================================================
        $display("\n========== CSR CONFIGURATION ==========");
        // ============================================================
        axil_write(12'h000, 32'h0000_0001);
        axil_write(12'h004, 32'h0000_0003);
        axil_write(12'h008, 32'h0000_0007);
        axil_read(12'h000, rd_data);
        check("CSR: enable", rd_data, 32'h1);
        axil_read(12'h004, rd_data);
        check("CSR: arb mode RR", rd_data, 32'h3);
        axil_read(12'h068, rd_data);
        check("CSR: aging thresh reset", rd_data, 32'h0);
        axil_write(12'h068, 32'h0000_0005);
        axil_read(12'h068, rd_data);
        check("CSR: aging thresh write/read", rd_data, 32'h5);
        // ============================================================
        $display("\n========== SINGLE READ: port 0 ==========");
        // ============================================================
        // C0: Drive AR on ingress port 0
        @(posedge aclk); #1;
        s_axi_in_arid[0]    = 6'h01;
        s_axi_in_araddr[0]  = 32'hA000_0000;
        s_axi_in_arlen[0]   = 8'd0;
        s_axi_in_arsize[0]  = 3'b011;
        s_axi_in_arburst[0] = 2'b01;
        s_axi_in_arqos[0]   = 4'h0;
        s_axi_in_arvalid[0] = 1'b1;
        // C1: Ingress captures (arvalid && arready on C0 posedge). ar_held goes 1.
        @(posedge aclk); #1;
        $display("  [DBG] C1: arready=%b ar_req_valid_expected=1", s_axi_in_arready[0]);
        s_axi_in_arvalid[0] = 1'b0;
        // C1: the arbiter has granted, but the AR register slice adds one cycle
        check("RD: egress arvalid not yet (AR slice adds 1 cycle)", m_axi_out_arvalid, 0);
        // C2: Combinational chain settled: arbiter grants, egress arvalid should be 1.
        @(posedge aclk); #1;
        $display("  [DBG] C2: arvalid_out=%b arid=0x%0h araddr=0x%0h",
                 m_axi_out_arvalid, m_axi_out_arid, m_axi_out_araddr);
        check("RD: egress arvalid", m_axi_out_arvalid, 1);
        check("RD: egress arid", m_axi_out_arid, 6'h01);
        check("RD: egress araddr", m_axi_out_araddr, 32'hA000_0000);
        // C3: Accept on egress
        m_axi_out_arready = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_arready = 1'b0;
        $display("  [DBG] Egress AR accepted. ar_issue fired.");
        // C4-5: ar_held clears (ar_req_taken fired). arvalid_out should drop.
        @(posedge aclk); #1;
        @(posedge aclk); #1;
        check("RD: arvalid cleared", m_axi_out_arvalid, 0);
        // Memory sends R response
        @(posedge aclk); #1;
        m_axi_out_rid    = 6'h01;
        m_axi_out_rdata  = 64'hDEAD_BEEF_1111_1111;
        m_axi_out_rresp  = 2'b00;
        m_axi_out_rlast  = 1'b1;
        m_axi_out_rvalid = 1'b1;
        @(posedge aclk); #1;
        $display("  [DBG] R resp: rready=%b", m_axi_out_rready);
        m_axi_out_rvalid = 1'b0;
        repeat (2) @(posedge aclk);
        $display("  [DBG] Read transaction complete");
        check("RD route: port 0 got 1 R beat", r_cnt[0], 1);
        check("RD route: port 0 rdata", r_last_data[0], 64'hDEAD_BEEF_1111_1111);
        check("RD route: port 0 rid", r_last_id[0], 6'h01);
        check("RD route: ports 1/2 got nothing", r_cnt[1] + r_cnt[2], 0);
        // ============================================================
        $display("\n========== SINGLE WRITE: port 0 ==========");
        // ============================================================
        // Drive AW + W on same cycle
        @(posedge aclk); #1;
        s_axi_in_awid[0]    = 6'h02;
        s_axi_in_awaddr[0]  = 32'hB000_0000;
        s_axi_in_awlen[0]   = 8'd0;
        s_axi_in_awsize[0]  = 3'b011;
        s_axi_in_awburst[0] = 2'b01;
        s_axi_in_awqos[0]   = 4'h0;
        s_axi_in_awvalid[0] = 1'b1;
        s_axi_in_wdata[0]   = 64'hCAFE_BABE_0000_0001;
        s_axi_in_wstrb[0]   = 8'hFF;
        s_axi_in_wlast[0]   = 1'b1;
        s_axi_in_wvalid[0]  = 1'b1;
        // C1: AW + W captured
        @(posedge aclk); #1;
        $display("  [DBG] WR C1: awready=%b wready=%b", s_axi_in_awready[0], s_axi_in_wready[0]);
        s_axi_in_awvalid[0] = 0;
        s_axi_in_wvalid[0]  = 0;
        // C2: Arbiter grants AW, egress awvalid should be 1
        @(posedge aclk); #1;
        $display("  [DBG] WR C2: awvalid_out=%b awid=0x%0h", m_axi_out_awvalid, m_axi_out_awid);
        check("WR: egress awvalid", m_axi_out_awvalid, 1);
        check("WR: egress awid", m_axi_out_awid, 6'h02);
        check("WR: egress awaddr", m_axi_out_awaddr, 32'hB000_0000);
        // Accept AW
        m_axi_out_awready = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_awready = 1'b0;
        $display("  [DBG] AW accepted. aw_issue fired -> wdata_steer locks to port 0");
        // wdata_steer now owns port 0. Next cycle wvalid should appear.
        @(posedge aclk); #1;
        $display("  [DBG] wvalid=%b wdata=0x%0h wlast=%b", m_axi_out_wvalid, m_axi_out_wdata, m_axi_out_wlast);
        check("WR: egress wvalid", m_axi_out_wvalid, 1);
        check("WR: egress wdata", m_axi_out_wdata, 64'hCAFE_BABE_0000_0001);
        check("WR: egress wlast", m_axi_out_wlast, 1);
        // Accept W
        m_axi_out_wready = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_wready = 1'b0;
        $display("  [DBG] W accepted");
        repeat (2) @(posedge aclk);
        // B response
        @(posedge aclk); #1;
        m_axi_out_bid    = 6'h02;
        m_axi_out_bresp  = 2'b00;
        m_axi_out_bvalid = 1'b1;
        @(posedge aclk); #1;
        $display("  [DBG] bready=%b bvalid=%b", m_axi_out_bready, m_axi_out_bvalid);
        m_axi_out_bvalid = 1'b0;
        repeat (2) @(posedge aclk);
        $display("  [DBG] Write transaction complete");
        check("WR route: port 0 got 1 B", b_cnt[0], 1);
        check("WR route: port 0 bid", b_last_id[0], 6'h02);
        check("WR route: ports 1/2 got nothing", b_cnt[1] + b_cnt[2], 0);
        // ============================================================
        $display("\n========== READ FROM PORT 1 ==========");
        // ============================================================
        @(posedge aclk); #1;
        s_axi_in_arid[1]    = 6'h03;
        s_axi_in_araddr[1]  = 32'hC000_0000;
        s_axi_in_arlen[1]   = 8'd0;
        s_axi_in_arsize[1]  = 3'b011;
        s_axi_in_arburst[1] = 2'b01;
        s_axi_in_arqos[1]   = 4'h0;
        s_axi_in_arvalid[1] = 1'b1;
        @(posedge aclk); #1; // capture
        s_axi_in_arvalid[1] = 0;
        @(posedge aclk); #1; // arbiter grants
        $display("  [DBG] Port1: arvalid_out=%b arid=0x%0h", m_axi_out_arvalid, m_axi_out_arid);
        check("Port1 RD: arvalid", m_axi_out_arvalid, 1);
        check("Port1 RD: arid", m_axi_out_arid, 6'h03);
        check("Port1 RD: araddr", m_axi_out_araddr, 32'hC000_0000);
        // Accept
        m_axi_out_arready = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_arready = 1'b0;
        // R response
        @(posedge aclk); #1;
        m_axi_out_rid    = 6'h03;
        m_axi_out_rdata  = 64'hAAAA_BBBB_CCCC_DDDD;
        m_axi_out_rlast  = 1'b1;
        m_axi_out_rvalid = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_rvalid = 1'b0;
        repeat (2) @(posedge aclk);
        $display("  [DBG] Port 1 read complete");
        check("Port1 route: port 1 got the R beat", r_cnt[1], 1);
        check("Port1 route: rdata", r_last_data[1], 64'hAAAA_BBBB_CCCC_DDDD);
        check("Port1 route: port 0 count unchanged", r_cnt[0], 1);
        // ============================================================
        $display("\n========== READ FROM PORT 2 ==========");
        // ============================================================
        @(posedge aclk); #1;
        s_axi_in_arid[2]    = 6'h04;
        s_axi_in_araddr[2]  = 32'hD000_0000;
        s_axi_in_arlen[2]   = 8'd0;
        s_axi_in_arsize[2]  = 3'b011;
        s_axi_in_arburst[2] = 2'b01;
        s_axi_in_arvalid[2] = 1'b1;
        @(posedge aclk); #1;
        s_axi_in_arvalid[2] = 0;
        @(posedge aclk); #1;
        check("Port2 RD: arvalid", m_axi_out_arvalid, 1);
        check("Port2 RD: arid", m_axi_out_arid, 6'h04);
        m_axi_out_arready = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_arready = 1'b0;
        @(posedge aclk); #1;
        m_axi_out_rid    = 6'h04;
        m_axi_out_rdata  = 64'hEEEE_FFFF_0000_1111;
        m_axi_out_rlast  = 1'b1;
        m_axi_out_rvalid = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_rvalid = 1'b0;
        repeat (2) @(posedge aclk);
        $display("  [DBG] Port 2 read complete");
        check("Port2 route: port 2 got the R beat", r_cnt[2], 1);
        check("Port2 route: rdata", r_last_data[2], 64'hEEEE_FFFF_0000_1111);
        check("Port2 route: other ports unchanged", r_cnt[0] + r_cnt[1], 2);
        // ============================================================
        $display("\n========== COUNTER READBACK ==========");
        // ============================================================
        axil_read(12'h100, rd_data);
        $display("  [INFO] ISSUED_RD_0 = %0d", rd_data);
        check_nonzero("Counter: ISSUED_RD_0", rd_data);
        axil_read(12'h104, rd_data);
        $display("  [INFO] ISSUED_RD_1 = %0d", rd_data);
        check_nonzero("Counter: ISSUED_RD_1", rd_data);
        axil_read(12'h108, rd_data);
        $display("  [INFO] ISSUED_RD_2 = %0d", rd_data);
        check_nonzero("Counter: ISSUED_RD_2", rd_data);
        axil_read(12'h10C, rd_data);
        $display("  [INFO] ISSUED_WR_0 = %0d", rd_data);
        check_nonzero("Counter: ISSUED_WR_0", rd_data);
        axil_read(12'h118, rd_data);
        $display("  [INFO] COMP_RD_0 = %0d", rd_data);
        check_nonzero("Counter: COMP_RD_0", rd_data);
        axil_read(12'h124, rd_data);
        $display("  [INFO] COMP_WR_0 = %0d", rd_data);
        check_nonzero("Counter: COMP_WR_0", rd_data);
        axil_read(12'h130, rd_data);
        $display("  [INFO] BYTES_RD_0 = %0d", rd_data);
        check("Counter: BYTES_RD_0", rd_data, 32'd8);
        axil_read(12'h134, rd_data);
        $display("  [INFO] BYTES_RD_1 = %0d", rd_data);
        check("Counter: BYTES_RD_1", rd_data, 32'd8);
        axil_read(12'h138, rd_data);
        $display("  [INFO] BYTES_RD_2 = %0d", rd_data);
        check("Counter: BYTES_RD_2", rd_data, 32'd8);
        axil_read(12'h13C, rd_data);
        $display("  [INFO] BYTES_WR_0 = %0d", rd_data);
        check("Counter: BYTES_WR_0", rd_data, 32'd8);
        axil_read(12'h200, rd_data);
        axil_read(12'h20C, rd_data2);
        axil_read(12'h218, rd_data3);
        axil_read(12'h224, rd_data4);
        bin_sum = rd_data + rd_data2 + rd_data3 + rd_data4;
        check("Counter: LAT_BIN_SUM_0", bin_sum, 32'd1);
        axil_read(12'h204, rd_data);
        axil_read(12'h210, rd_data2);
        axil_read(12'h21C, rd_data3);
        axil_read(12'h228, rd_data4);
        bin_sum = rd_data + rd_data2 + rd_data3 + rd_data4;
        check("Counter: LAT_BIN_SUM_1", bin_sum, 32'd1);
        axil_read(12'h208, rd_data);
        axil_read(12'h214, rd_data2);
        axil_read(12'h220, rd_data3);
        axil_read(12'h22C, rd_data4);
        bin_sum = rd_data + rd_data2 + rd_data3 + rd_data4;
        check("Counter: LAT_BIN_SUM_2", bin_sum, 32'd1);
        axil_read(12'h178, rd_data);
        $display("  [INFO] GLOBAL_CYCLE_LO = %0d", rd_data);
        check_nonzero("Counter: GLOBAL_CYCLE_LO", rd_data);
        // ============================================================
        $display("\n========== W-STEER AW GATING ==========");
        // ============================================================
        // First write: 2 beats on port 0. Hold WREADY low after AW accept so a
        // second AW must be blocked until the final write beat is accepted.
        @(posedge aclk); #1;
        s_axi_in_awid[0]    = 6'h05;
        s_axi_in_awaddr[0]  = 32'hE000_0000;
        s_axi_in_awlen[0]   = 8'd1;
        s_axi_in_awsize[0]  = 3'b011;
        s_axi_in_awburst[0] = 2'b01;
        s_axi_in_awqos[0]   = 4'h0;
        s_axi_in_awvalid[0] = 1'b1;
        s_axi_in_wdata[0]   = 64'h1111_2222_3333_4444;
        s_axi_in_wstrb[0]   = 8'hFF;
        s_axi_in_wlast[0]   = 1'b0;
        s_axi_in_wvalid[0]  = 1'b1;
        @(posedge aclk); #1;
        s_axi_in_awvalid[0] = 1'b0;
        s_axi_in_wdata[0]   = 64'h5555_6666_7777_8888;
        s_axi_in_wlast[0]   = 1'b1;
        @(posedge aclk); #1;
        s_axi_in_wvalid[0]  = 1'b0;
        check("W-steer gate: first awvalid", m_axi_out_awvalid, 1);
        check("W-steer gate: first awid", m_axi_out_awid, 6'h05);
        m_axi_out_awready = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_awready = 1'b0;
        // Stop the first write on the W channel. The next AW must be blocked.
        @(posedge aclk); #1;
        check("W-steer gate: first wvalid", m_axi_out_wvalid, 1);
        // Queue a second write on port 1 while the first burst is still active.
        s_axi_in_awid[1]    = 6'h06;
        s_axi_in_awaddr[1]  = 32'hE100_0000;
        s_axi_in_awlen[1]   = 8'd0;
        s_axi_in_awsize[1]  = 3'b011;
        s_axi_in_awburst[1] = 2'b01;
        s_axi_in_awqos[1]   = 4'h0;
        s_axi_in_awvalid[1] = 1'b1;
        s_axi_in_wdata[1]   = 64'h9999_AAAA_BBBB_CCCC;
        s_axi_in_wstrb[1]   = 8'hFF;
        s_axi_in_wlast[1]   = 1'b1;
        s_axi_in_wvalid[1]  = 1'b1;
        @(posedge aclk); #1;
        s_axi_in_awvalid[1] = 1'b0;
        s_axi_in_wvalid[1]  = 1'b0;
        check("W-steer gate: second aw blocked", m_axi_out_awvalid, 0);
        // Drain the first write burst.
        m_axi_out_wready = 1'b1;
        @(posedge aclk); #1;
        @(posedge aclk); #1;
        m_axi_out_wready = 1'b0;
        // Once the final write beat is accepted, the blocked AW can proceed.
        @(posedge aclk); #1;
        check("W-steer gate: second aw released", m_axi_out_awvalid, 1);
        check("W-steer gate: second awid", m_axi_out_awid, 6'h06);
        m_axi_out_awready = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_awready = 1'b0;
        @(posedge aclk); #1;
        check("W-steer gate: second wvalid", m_axi_out_wvalid, 1);
        m_axi_out_wready = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_wready = 1'b0;
        // Complete both writes with B responses.
        @(posedge aclk); #1;
        m_axi_out_bid    = 6'h05;
        m_axi_out_bresp  = 2'b00;
        m_axi_out_bvalid = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_bvalid = 1'b0;
        @(posedge aclk); #1;
        m_axi_out_bid    = 6'h06;
        m_axi_out_bresp  = 2'b00;
        m_axi_out_bvalid = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_bvalid = 1'b0;
        repeat (2) @(posedge aclk);
        check("W-steer gate: B for id 0x05 -> port 0", b_cnt[0], 2);
        check("W-steer gate: B for id 0x06 -> port 1", b_cnt[1], 1);
        check("W-steer gate: port 1 bid", b_last_id[1], 6'h06);
        // ============================================================
        $display("\n========== CLEAR COUNTERS ==========");
        // ============================================================
        axil_write(12'h060, 32'h0000_0001);
        repeat (3) @(posedge aclk);
        axil_read(12'h100, rd_data);
        check("After clear: ISSUED_RD_0 = 0", rd_data, 0);
        axil_read(12'h10C, rd_data);
        check("After clear: ISSUED_WR_0 = 0", rd_data, 0);
        axil_read(12'h200, rd_data);
        check("After clear: LAT_BIN0_0 = 0", rd_data, 0);
        axil_read(12'h20C, rd_data);
        check("After clear: LAT_BIN1_0 = 0", rd_data, 0);
        axil_read(12'h218, rd_data);
        check("After clear: LAT_BIN2_0 = 0", rd_data, 0);
        axil_read(12'h224, rd_data);
        check("After clear: LAT_BIN3_0 = 0", rd_data, 0);
        // ============================================================
        $display("\n========== AR STABILITY WHILE ARBITRATION CHANGES ==========");
        // ============================================================
        // Port 2 requests alone and is stalled at the egress (ARREADY low).
        // Port 0 then requests too. In the original design ARADDR came straight
        // from the arbiter and could switch to port 0 mid-stall; with the AR
        // slice the stalled request must stay on the bus until accepted.
        axil_write(12'h004, 32'h0000_0000);     // fixed priority: port 0 > 1 > 2
        @(posedge aclk); #1;
        s_axi_in_arid[2] = 6'h07; s_axi_in_araddr[2] = 32'h7000_0000; s_axi_in_arlen[2] = 8'd0;
        s_axi_in_arsize[2] = 3'b011; s_axi_in_arburst[2] = 2'b01; s_axi_in_arvalid[2] = 1'b1;
        @(posedge aclk); #1;
        s_axi_in_arvalid[2] = 1'b0;
        @(posedge aclk); #1;
        check("Stall: port 2 request on the bus", m_axi_out_araddr, 32'h7000_0000);
        // higher-priority port 0 arrives while port 2 is stalled
        s_axi_in_arid[0] = 6'h08; s_axi_in_araddr[0] = 32'h8000_0000; s_axi_in_arlen[0] = 8'd0;
        s_axi_in_arsize[0] = 3'b011; s_axi_in_arburst[0] = 2'b01; s_axi_in_arvalid[0] = 1'b1;
        @(posedge aclk); #1;
        s_axi_in_arvalid[0] = 1'b0;
        repeat (4) begin
            @(posedge aclk); #1;
            check("Stall: ARVALID held", m_axi_out_arvalid, 1);
            check("Stall: ARADDR still port 2", m_axi_out_araddr, 32'h7000_0000);
        end
        m_axi_out_arready = 1'b1;               // accept port 2
        @(posedge aclk); #1;
        check("After accept: next request is port 0", m_axi_out_araddr, 32'h8000_0000);
        check("After accept: ARVALID", m_axi_out_arvalid, 1);
        @(posedge aclk); #1;                    // accept port 0
        m_axi_out_arready = 1'b0;
        // responses, in the opposite order to the requests (different IDs may reorder)
        m_axi_out_rid = 6'h08; m_axi_out_rdata = 64'h0808_0808_0808_0808;
        m_axi_out_rresp = 2'b00; m_axi_out_rlast = 1'b1; m_axi_out_rvalid = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_rid = 6'h07; m_axi_out_rdata = 64'h0707_0707_0707_0707;
        @(posedge aclk); #1;
        m_axi_out_rvalid = 1'b0;
        repeat (3) @(posedge aclk); #1;
        check("Reorder route: id 0x08 -> port 0", r_last_id[0], 6'h08);
        check("Reorder route: port 0 data", r_last_data[0], 64'h0808_0808_0808_0808);
        check("Reorder route: id 0x07 -> port 2", r_last_id[2], 6'h07);
        check("Reorder route: port 2 data", r_last_data[2], 64'h0707_0707_0707_0707);

        // ============================================================
        $display("\n========== READ LATENCY COUNTER = BUS LATENCY ==========");
        // ============================================================
        // The read is held in the AR slice for 3 cycles first; that wait must
        // not show up in the latency counters.
        axil_write(12'h060, 32'h0000_0001);     // clear counters
        @(posedge aclk); #1;
        s_axi_in_arid[1] = 6'h09; s_axi_in_araddr[1] = 32'h9000_0000; s_axi_in_arlen[1] = 8'd3;
        s_axi_in_arsize[1] = 3'b011; s_axi_in_arburst[1] = 2'b01; s_axi_in_arvalid[1] = 1'b1;
        @(posedge aclk); #1;
        s_axi_in_arvalid[1] = 1'b0;
        repeat (3) @(posedge aclk); #1;         // leave it stalled for a while
        m_axi_out_arready = 1'b1;
        @(posedge aclk); #1;
        m_axi_out_arready = 1'b0;
        repeat (6) @(posedge aclk); #1;         // memory latency
        for (int k = 0; k < 4; k++) begin       // 4-beat burst, RLAST on the last
            m_axi_out_rid = 6'h09; m_axi_out_rdata = 64'h0909_0000_0000_0000 + k;
            m_axi_out_rresp = 2'b00; m_axi_out_rlast = (k == 3); m_axi_out_rvalid = 1'b1;
            @(posedge aclk); #1;
        end
        m_axi_out_rvalid = 1'b0; m_axi_out_rlast = 1'b0;
        repeat (4) @(posedge aclk); #1;
        $display("  [INFO] bus latency (egress AR handshake -> RLAST handshake) = %0d cycles", r_hs_cyc - ar_hs_cyc);
        $display("  [INFO] cycles the request waited in the AR slice for ARREADY = %0d", ar_hs_cyc - ar_in_cyc);
        // The scoreboard records a read at its m_axi_out AR handshake and
        // completes it when RLAST leaves the R slice, so the sample is exactly
        // the bus latency: time waiting in the AR slice is not counted.
        axil_read(12'h170, rd_data);            // LAT_MAX_1
        check("Latency: LAT_MAX_1 = bus latency (AR handshake -> RLAST handshake)", rd_data, r_hs_cyc - ar_hs_cyc);
        axil_read(12'h164, rd_data);            // LAT_SUM_1
        check("Latency: LAT_SUM_1 (single read) = LAT_MAX_1", rd_data, r_hs_cyc - ar_hs_cyc);
        axil_read(12'h134, rd_data);            // BYTES_RD_1
        check("Latency: BYTES_RD_1 = 4 beats x 8 B", rd_data, 32'd32);
        check("Latency: port 1 received 4 R beats", r_cnt[1], 5);

        // ============================================================
        $display("\n========== FASTEST RESPONSE, REUSED ID ==========");
        // ============================================================
        // ID 0x09 last belonged to port 1. Port 0 now issues ID 0x09 and the
        // memory answers in the very next cycle. The scoreboard writes its
        // tables one cycle after the AR handshake, which must still be in time.
        begin
            int r0;
            r0 = r_cnt[0];
            @(posedge aclk); #1;
            s_axi_in_arid[0] = 6'h09; s_axi_in_araddr[0] = 32'hA900_0000; s_axi_in_arlen[0] = 8'd0;
            s_axi_in_arsize[0] = 3'b011; s_axi_in_arburst[0] = 2'b01; s_axi_in_arvalid[0] = 1'b1;
            m_axi_out_arready = 1'b1;
            @(posedge aclk); #1;
            s_axi_in_arvalid[0] = 1'b0;
            while (!m_axi_out_arvalid) begin @(posedge aclk); #1; end
            @(posedge aclk); #1;                // AR handshake on this edge
            m_axi_out_arready = 1'b0;
            m_axi_out_rid = 6'h09; m_axi_out_rdata = 64'h0909_FA57_0000_0000;
            m_axi_out_rresp = 2'b00; m_axi_out_rlast = 1'b1; m_axi_out_rvalid = 1'b1;
            @(posedge aclk); #1;                // R handshake one cycle after AR
            m_axi_out_rvalid = 1'b0; m_axi_out_rlast = 1'b0;
            repeat (3) @(posedge aclk); #1;
            check("Fastest R: delivered to port 0", r_cnt[0] - r0, 1);
            check("Fastest R: port 0 data", r_last_data[0], 64'h0909_FA57_0000_0000);
            check("Fastest R: not to port 1", r_cnt[1], 5);
        end

        // ============================================================
        check("No AXI stability assertion failures", sva_fail, 0);
        // ============================================================
        // ============================================================
        $display("\n==========================================");
        $display("  RESULTS: %0d/%0d passed, %0d failed", pass_count, test_count, fail_count);
        $display("==========================================\n");
        repeat (10) @(posedge aclk);
        $finish;
    end
endmodule