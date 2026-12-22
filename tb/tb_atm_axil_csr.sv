`timescale 1ns / 1ps

import atm_pkg::*;

module tb_atm_axil_csr;

    localparam int CLK_PERIOD = 10;
    localparam int AXIL_ADDR_W = atm_pkg::AXIL_ADDR_W;
    localparam int CNT_W = atm_pkg::CNT_W;
    localparam int N_INGRESS = atm_pkg::N_INGRESS;

    // Clock and reset
    logic aclk = 0;
    logic aresetn = 0;
    always #(CLK_PERIOD/2) aclk = ~aclk;

    // AXI-Lite signals
    logic [AXIL_ADDR_W-1:0] s_axil_ctrl_awaddr;
    logic s_axil_ctrl_awvalid;
    logic s_axil_ctrl_awready;
    logic [31:0] s_axil_ctrl_wdata;
    logic [3:0] s_axil_ctrl_wstrb;
    logic s_axil_ctrl_wvalid;
    logic s_axil_ctrl_wready;
    logic [1:0] s_axil_ctrl_bresp;
    logic s_axil_ctrl_bvalid;
    logic s_axil_ctrl_bready;
    logic [AXIL_ADDR_W-1:0] s_axil_ctrl_araddr;
    logic s_axil_ctrl_arvalid;
    logic s_axil_ctrl_arready;
    logic [31:0] s_axil_ctrl_rdata;
    logic [1:0] s_axil_ctrl_rresp;
    logic s_axil_ctrl_rvalid;
    logic s_axil_ctrl_rready;

    // Config outputs
    logic ctrl_enable, ctrl_soft_reset, ctrl_exp_start, ctrl_exp_stop;
    logic ar_mode, aw_mode;
    logic [N_INGRESS-1:0] ingress_enable_mask;
    logic [2:0] priority_cfg;
    logic qos_override_en;
    logic [31:0] aging_thresh;
    logic [CNT_W-1:0] rd_cap [N_INGRESS-1:0];
    logic [CNT_W-1:0] wr_cap [N_INGRESS-1:0];
    logic [3:0] arqos_cfg [N_INGRESS-1:0];
    logic [3:0] awqos_cfg [N_INGRESS-1:0];
    logic clear_counters, latch_snapshot;

    // Status inputs - tie to known patterns for read verification
    logic [CNT_W-1:0] status_flags;
    logic [CNT_W-1:0] rd_outstanding [N_INGRESS-1:0];
    logic [CNT_W-1:0] wr_outstanding [N_INGRESS-1:0];
    logic [1:0] curr_ar_winner, curr_aw_winner;
    logic [CNT_W-1:0] issued_rd_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] issued_wr_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] comp_rd_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] comp_wr_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] byte_rd_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] byte_wr_count [N_INGRESS-1:0];
    logic [CNT_W-1:0] stall_arb [N_INGRESS-1:0];
    logic [CNT_W-1:0] stall_admit [N_INGRESS-1:0];
    logic [CNT_W-1:0] lat_sum [N_INGRESS-1:0];
    logic [CNT_W-1:0] max_latency [N_INGRESS-1:0];
    logic [CNT_W-1:0] global_cycle_lo, global_cycle_hi;
    logic [CNT_W-1:0] lat_bin0 [N_INGRESS-1:0];
    logic [CNT_W-1:0] lat_bin1 [N_INGRESS-1:0];
    logic [CNT_W-1:0] lat_bin2 [N_INGRESS-1:0];
    logic [CNT_W-1:0] lat_bin3 [N_INGRESS-1:0];

    // Test tracking
    int test_count = 0;
    int pass_count = 0;
    int fail_count = 0;

    // DUT
    atm_axil_csr dut (.*);

    //=========================================================================
    // Race-free timing convention: every drive and every check happens 1 ns
    // after a rising edge. Handshakes are decided by sampling READY before the
    // edge, so no simulator-dependent event ordering is involved.
    //=========================================================================
    task automatic tick(); @(posedge aclk); #1; endtask

    //=========================================================================
    // AXI-Lite write: AW and W together, then wait for B
    //=========================================================================
    task automatic axil_write(input logic [AXIL_ADDR_W-1:0] addr, input logic [31:0] data);
        logic aw_hs, w_hs;
        s_axil_ctrl_awaddr  = addr;
        s_axil_ctrl_awvalid = 1'b1;
        s_axil_ctrl_wdata   = data;
        s_axil_ctrl_wstrb   = 4'hF;
        s_axil_ctrl_wvalid  = 1'b1;
        s_axil_ctrl_bready  = 1'b1;
        while (s_axil_ctrl_awvalid || s_axil_ctrl_wvalid) begin
            aw_hs = s_axil_ctrl_awvalid && s_axil_ctrl_awready;   // what the next edge does
            w_hs  = s_axil_ctrl_wvalid  && s_axil_ctrl_wready;
            tick();
            if (aw_hs) s_axil_ctrl_awvalid = 1'b0;
            if (w_hs)  s_axil_ctrl_wvalid  = 1'b0;
        end
        while (!s_axil_ctrl_bvalid) tick();
        tick();                                   // B handshake on this edge
        s_axil_ctrl_bready = 1'b0;
    endtask

    //=========================================================================
    // AXI-Lite read: returns RDATA
    //=========================================================================
    task automatic axil_read(input logic [AXIL_ADDR_W-1:0] addr, output logic [31:0] data);
        s_axil_ctrl_araddr  = addr;
        s_axil_ctrl_arvalid = 1'b1;
        s_axil_ctrl_rready  = 1'b1;
        while (!s_axil_ctrl_arready) tick();
        tick();                                   // AR handshake on this edge
        s_axil_ctrl_arvalid = 1'b0;
        while (!s_axil_ctrl_rvalid) tick();
        data = s_axil_ctrl_rdata;
        tick();                                   // R handshake on this edge
        s_axil_ctrl_rready = 1'b0;
    endtask

    //=========================================================================
    // Pulse monitors: count every cycle each one-cycle control pulse is high
    // (sampled on the falling edge, so no race with the DUT's flops)
    //=========================================================================
    int n_soft_reset = 0, n_exp_start = 0, n_exp_stop = 0, n_clear = 0, n_snapshot = 0;
    always @(negedge aclk) if (aresetn) begin
        if (ctrl_soft_reset) n_soft_reset++;
        if (ctrl_exp_start)  n_exp_start++;
        if (ctrl_exp_stop)   n_exp_stop++;
        if (clear_counters)  n_clear++;
        if (latch_snapshot)  n_snapshot++;
    end

    //=========================================================================
    // Check helper
    //=========================================================================
    task automatic check(input string name, input logic [31:0] got, input logic [31:0] exp);
        test_count++;
        if (got === exp) begin
            pass_count++;
            $display("[PASS] %s: got 0x%08h", name, got);
        end else begin
            fail_count++;
            $display("[FAIL] %s: got 0x%08h, expected 0x%08h", name, got, exp);
        end
    endtask

    //=========================================================================
    // Stimulus
    //=========================================================================
    logic [31:0] rd_data;

    initial begin
        // Init all AXI-Lite signals idle
        s_axil_ctrl_awaddr  = '0;
        s_axil_ctrl_awvalid = 0;
        s_axil_ctrl_wdata   = '0;
        s_axil_ctrl_wstrb   = '0;
        s_axil_ctrl_wvalid  = 0;
        s_axil_ctrl_bready  = 0;
        s_axil_ctrl_araddr  = '0;
        s_axil_ctrl_arvalid = 0;
        s_axil_ctrl_rready  = 0;

        // Tie status inputs to known patterns
        status_flags = 32'hCAFE_0001;
        curr_ar_winner = 2'd1;
        curr_aw_winner = 2'd2;
        global_cycle_lo = 32'hAAAA_BBBB;
        global_cycle_hi = 32'hCCCC_DDDD;
        for (int i = 0; i < N_INGRESS; i++) begin
            rd_outstanding[i]  = 32'h10 + i;
            wr_outstanding[i]  = 32'h20 + i;
            issued_rd_count[i] = 32'h100 + i;
            issued_wr_count[i] = 32'h200 + i;
            comp_rd_count[i]   = 32'h300 + i;
            comp_wr_count[i]   = 32'h400 + i;
            byte_rd_count[i]   = 32'h500 + i;
            byte_wr_count[i]   = 32'h600 + i;
            stall_arb[i]       = 32'h700 + i;
            stall_admit[i]     = 32'h800 + i;
            lat_sum[i]         = 32'h900 + i;
            max_latency[i]     = 32'hA00 + i;
            lat_bin0[i]        = 32'hB00 + i;
            lat_bin1[i]        = 32'hC00 + i;
            lat_bin2[i]        = 32'hD00 + i;
            lat_bin3[i]        = 32'hE00 + i;
        end

        // Reset
        aresetn = 0;
        repeat (5) tick();
        aresetn = 1;
        repeat (2) tick();

        $display("\n========== RESET DEFAULT CHECKS ==========");

        axil_read(12'h000, rd_data);
        check("CTRL reset", rd_data, 32'h0000_0000);

        axil_read(12'h004, rd_data);
        check("ARB_MODE reset", rd_data, 32'h0000_0000);

        axil_read(12'h008, rd_data);
        check("ENABLE_MASK reset", rd_data, 32'h0000_0007);

        // Outstanding counters are 8 bits, so caps reset to (and clamp at) 255
        axil_read(12'h020, rd_data);
        check("RD_CAP_0 reset", rd_data, 32'h0000_00FF);

        axil_read(12'h02C, rd_data);
        check("WR_CAP_0 reset", rd_data, 32'h0000_00FF);

        axil_read(12'h040, rd_data);
        check("ARQOS_0 reset", rd_data, 32'h0000_0000);

        axil_read(12'h068, rd_data);
        check("AGING_THRESH reset", rd_data, 32'h0000_0000);

        $display("\n========== WRITE-READBACK TESTS ==========");

        // CTRL register - enable bit
        axil_write(12'h000, 32'h0000_0001);
        axil_read(12'h000, rd_data);
        check("CTRL enable", rd_data, 32'h0000_0001);

        // ARB_MODE
        axil_write(12'h004, 32'h0000_0003);
        axil_read(12'h004, rd_data);
        check("ARB_MODE rr both", rd_data, 32'h0000_0003);

        // ENABLE_MASK - disable port 1
        axil_write(12'h008, 32'h0000_0005);
        axil_read(12'h008, rd_data);
        check("ENABLE_MASK 101", rd_data, 32'h0000_0005);

        // PRIORITY_CFG
        axil_write(12'h00C, 32'h0000_0005);
        axil_read(12'h00C, rd_data);
        check("PRIORITY_CFG", rd_data, 32'h0000_0005);

        // QOS_CTRL
        axil_write(12'h010, 32'h0000_0001);
        axil_read(12'h010, rd_data);
        check("QOS_CTRL enable", rd_data, 32'h0000_0001);

        // RD_CAP_1
        axil_write(12'h024, 32'h0000_0010);
        axil_read(12'h024, rd_data);
        check("RD_CAP_1", rd_data, 32'h0000_0010);

        // WR_CAP_2
        axil_write(12'h034, 32'h0000_0020);
        axil_read(12'h034, rd_data);
        check("WR_CAP_2", rd_data, 32'h0000_0020);

        // ARQOS_0
        axil_write(12'h040, 32'h0000_000F);
        axil_read(12'h040, rd_data);
        check("ARQOS_0", rd_data, 32'h0000_000F);

        // AWQOS_2
        axil_write(12'h054, 32'h0000_000A);
        axil_read(12'h054, rd_data);
        check("AWQOS_2", rd_data, 32'h0000_000A);

        // AGING_THRESH
        axil_write(12'h068, 32'h0000_1234);
        axil_read(12'h068, rd_data);
        check("AGING_THRESH", rd_data, 32'h0000_1234);

        $display("\n========== PULSE REGISTER TESTS ==========");

        // Each command bit must produce exactly one cycle of its pulse
        axil_write(12'h000, 32'h0000_0003);  // enable + soft_reset
        repeat (2) tick();
        check("soft_reset: exactly one pulse cycle", n_soft_reset, 1);
        axil_read(12'h000, rd_data);
        check("CTRL soft_reset self-clears (only enable sticks)", rd_data, 32'h0000_0001);

        axil_write(12'h000, 32'h0000_0005);  // enable + exp_start
        axil_write(12'h000, 32'h0000_0009);  // enable + exp_stop
        repeat (2) tick();
        check("exp_start: exactly one pulse cycle", n_exp_start, 1);
        check("exp_stop: exactly one pulse cycle", n_exp_stop, 1);

        axil_write(12'h060, 32'h0000_0001);  // clear_counters
        repeat (2) tick();
        check("clear_counters: exactly one pulse cycle", n_clear, 1);
        check("clear_counters: low again", {31'd0, clear_counters}, 32'h0);

        axil_write(12'h060, 32'h0000_0002);  // latch_snapshot
        repeat (2) tick();
        check("latch_snapshot: exactly one pulse cycle", n_snapshot, 1);
        check("clear_counters not re-fired by snapshot write", n_clear, 1);

        $display("\n========== WRITE CLAMPING (8-bit caps, 16-bit aging) ==========");

        axil_write(12'h020, 32'h0000_0080);
        axil_read(12'h020, rd_data);
        check("RD_CAP_0 in range kept", rd_data, 32'h0000_0080);

        axil_write(12'h020, 32'h0000_1234);
        axil_read(12'h020, rd_data);
        check("RD_CAP_0 0x1234 clamps to 0xFF", rd_data, 32'h0000_00FF);

        axil_write(12'h030, 32'hFFFF_FFFF);
        axil_read(12'h030, rd_data);
        check("WR_CAP_1 0xFFFFFFFF clamps to 0xFF", rd_data, 32'h0000_00FF);

        axil_write(12'h028, 32'h0000_0000);
        axil_read(12'h028, rd_data);
        check("RD_CAP_2 zero allowed (blocks the port)", rd_data, 32'h0000_0000);

        axil_write(12'h068, 32'h0001_2345);
        axil_read(12'h068, rd_data);
        check("AGING_THRESH 0x12345 clamps to 0xFFFF", rd_data, 32'h0000_FFFF);

        axil_write(12'h068, 32'h0000_FFFF);
        axil_read(12'h068, rd_data);
        check("AGING_THRESH 0xFFFF kept", rd_data, 32'h0000_FFFF);

        $display("\n========== READ-ONLY STATUS REGISTER TESTS ==========");

        axil_read(12'h080, rd_data);
        check("STATUS_FLAGS", rd_data, 32'hCAFE_0001);

        axil_read(12'h09C, rd_data);
        check("CURR_WINNERS", rd_data, {26'd0, 2'd2, 2'd0, 2'd1});

        axil_read(12'h084, rd_data);
        check("RD_OUTSTANDING_0", rd_data, 32'h0000_0010);

        axil_read(12'h088, rd_data);
        check("RD_OUTSTANDING_1", rd_data, 32'h0000_0011);

        axil_read(12'h090, rd_data);
        check("WR_OUTSTANDING_0", rd_data, 32'h0000_0020);

        $display("\n========== PERF COUNTER READBACK TESTS ==========");

        axil_read(12'h100, rd_data);
        check("ISSUED_RD_0", rd_data, 32'h0000_0100);

        axil_read(12'h110, rd_data);
        check("ISSUED_WR_1", rd_data, 32'h0000_0201);

        axil_read(12'h118, rd_data);
        check("COMP_RD_0", rd_data, 32'h0000_0300);

        axil_read(12'h12C, rd_data);
        check("COMP_WR_2", rd_data, 32'h0000_0402);

        axil_read(12'h130, rd_data);
        check("BYTES_RD_0", rd_data, 32'h0000_0500);

        axil_read(12'h144, rd_data);
        check("BYTES_WR_2", rd_data, 32'h0000_0602);

        axil_read(12'h148, rd_data);
        check("STALL_ARB_0", rd_data, 32'h0000_0700);

        axil_read(12'h154, rd_data);
        check("STALL_ADMIT_0", rd_data, 32'h0000_0800);

        axil_read(12'h160, rd_data);
        check("LAT_SUM_0", rd_data, 32'h0000_0900);

        axil_read(12'h16C, rd_data);
        check("LAT_MAX_0", rd_data, 32'h0000_0A00);

        axil_read(12'h174, rd_data);
        check("LAT_MAX_2", rd_data, 32'h0000_0A02);

        axil_read(12'h178, rd_data);
        check("GLOBAL_CYCLE_LO", rd_data, 32'hAAAA_BBBB);

        axil_read(12'h17C, rd_data);
        check("GLOBAL_CYCLE_HI", rd_data, 32'hCCCC_DDDD);

        axil_read(12'h200, rd_data);
        check("LAT_BIN0_0", rd_data, 32'h0000_0B00);

        axil_read(12'h214, rd_data);
        check("LAT_BIN1_2", rd_data, 32'h0000_0C02);

        axil_read(12'h218, rd_data);
        check("LAT_BIN2_0", rd_data, 32'h0000_0D00);

        axil_read(12'h22C, rd_data);
        check("LAT_BIN3_2", rd_data, 32'h0000_0E02);

        $display("\n========== UNMAPPED ADDRESS TEST ==========");

        axil_read(12'hFFC, rd_data);
        check("UNMAPPED returns DEADBEEF", rd_data, 32'hDEAD_BEEF);

        // Write to read-only address - should be harmless
        axil_write(12'h100, 32'hFFFF_FFFF);
        axil_read(12'h100, rd_data);
        check("Write to RO ignored", rd_data, 32'h0000_0100);

        $display("\n==========================================");
        $display("  RESULTS: %0d/%0d passed, %0d failed", pass_count, test_count, fail_count);
        $display("==========================================\n");

        repeat (5) tick();
        $finish;
    end

endmodule