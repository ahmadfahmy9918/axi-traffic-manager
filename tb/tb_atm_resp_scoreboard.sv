`timescale 1ns / 1ps

import atm_pkg::*;

module tb_atm_resp_scoreboard;

    localparam int CLK_PERIOD = 10;
    localparam int ID_W = atm_pkg::ID_W;
    localparam int DATA_W = atm_pkg::DATA_W;
    localparam int N_INGRESS = atm_pkg::N_INGRESS;
    localparam int LAT_W = atm_pkg::LAT_W;

    // Clock and reset
    logic aclk = 0;
    logic aresetn = 0;
    always #(CLK_PERIOD/2) aclk = ~aclk;

    // Issue inputs
    logic ar_issue;
    logic [1:0] ar_issue_idx;
    logic [ID_W-1:0] ar_issue_id;
    logic [7:0] ar_issue_len;
    logic aw_issue;
    logic [1:0] aw_issue_idx;
    logic [ID_W-1:0] aw_issue_id;
    logic [7:0] aw_issue_len;

    // Completion outputs
    logic [N_INGRESS-1:0] rd_done_pulse;
    logic [N_INGRESS-1:0] wr_done_pulse;
    logic [LAT_W-1:0] rd_latency_sample [N_INGRESS-1:0];
    logic [LAT_W-1:0] wr_latency_sample [N_INGRESS-1:0];
    logic [7:0] rd_done_len [N_INGRESS-1:0];
    logic [7:0] wr_done_len [N_INGRESS-1:0];

    // Egress response inputs
    logic [ID_W-1:0] m_axi_out_bid;
    logic [1:0] m_axi_out_bresp;
    logic m_axi_out_bvalid;
    logic m_axi_out_bready;
    logic [ID_W-1:0] m_axi_out_rid;
    logic [DATA_W-1:0] m_axi_out_rdata;
    logic [1:0] m_axi_out_rresp;
    logic m_axi_out_rlast;
    logic m_axi_out_rvalid;
    logic m_axi_out_rready;

    // Routed ingress response outputs
    logic [N_INGRESS-1:0][ID_W-1:0] s_axi_in_bid;
    logic [N_INGRESS-1:0][1:0] s_axi_in_bresp;
    logic [N_INGRESS-1:0] s_axi_in_bvalid;
    logic [N_INGRESS-1:0] s_axi_in_bready;
    logic [N_INGRESS-1:0][ID_W-1:0] s_axi_in_rid;
    logic [N_INGRESS-1:0][DATA_W-1:0] s_axi_in_rdata;
    logic [N_INGRESS-1:0][1:0] s_axi_in_rresp;
    logic [N_INGRESS-1:0] s_axi_in_rlast;
    logic [N_INGRESS-1:0] s_axi_in_rvalid;
    logic [N_INGRESS-1:0] s_axi_in_rready;

    // Test tracking
    int test_count = 0;
    int pass_count = 0;
    int fail_count = 0;

    // DUT
    atm_resp_scoreboard dut (.*);

    //=========================================================================
    //=========================================================================
    // Race-free timing convention: every drive and every check happens 1 ns
    // after a rising edge, so results do not depend on simulator event order.
    //=========================================================================
    task automatic tick(); @(posedge aclk); #1; endtask


    task automatic check(input string name, input logic [63:0] got, input logic [63:0] exp);
        test_count++;
        if (got === exp) begin
            pass_count++;
            $display("[PASS] %s: got 0x%0h", name, got);
        end else begin
            fail_count++;
            $display("[FAIL] %s: got 0x%0h, expected 0x%0h", name, got, exp);
        end
    endtask

    //=========================================================================
    // Record an AR issue
    //=========================================================================
    task automatic record_ar(input logic [1:0] port, input logic [ID_W-1:0] id, input logic [7:0] len);
        tick();
        ar_issue     = 1'b1;
        ar_issue_idx = port;
        ar_issue_id  = id;
        ar_issue_len = len;
        tick();
        ar_issue = 1'b0;
    endtask

    //=========================================================================
    // Record an AW issue
    //=========================================================================
    task automatic record_aw(input logic [1:0] port, input logic [ID_W-1:0] id, input logic [7:0] len);
        tick();
        aw_issue     = 1'b1;
        aw_issue_idx = port;
        aw_issue_id  = id;
        aw_issue_len = len;
        tick();
        aw_issue = 1'b0;
    endtask

    //=========================================================================
    // Send a B response from egress
    //=========================================================================
    task automatic send_b(input logic [ID_W-1:0] id, input logic [1:0] resp);
        tick();
        m_axi_out_bid    = id;
        m_axi_out_bresp  = resp;
        m_axi_out_bvalid = 1'b1;
        tick();
        while (!m_axi_out_bready) tick();
        m_axi_out_bvalid = 1'b0;
    endtask

    //=========================================================================
    // Send a single R beat from egress
    //=========================================================================
    task automatic send_r(input logic [ID_W-1:0] id, input logic [DATA_W-1:0] data,
                          input logic [1:0] resp, input logic last);
        tick();
        m_axi_out_rid    = id;
        m_axi_out_rdata  = data;
        m_axi_out_rresp  = resp;
        m_axi_out_rlast  = last;
        m_axi_out_rvalid = 1'b1;
        tick();
        while (!m_axi_out_rready) tick();
        m_axi_out_rvalid = 1'b0;
    endtask

    //=========================================================================
    // Stimulus
    //=========================================================================
    initial begin
        // Init
        ar_issue = 0; ar_issue_idx = 0; ar_issue_id = 0; ar_issue_len = 0;
        aw_issue = 0; aw_issue_idx = 0; aw_issue_id = 0; aw_issue_len = 0;
        m_axi_out_bid = 0; m_axi_out_bresp = 0; m_axi_out_bvalid = 0;
        m_axi_out_rid = 0; m_axi_out_rdata = 0; m_axi_out_rresp = 0;
        m_axi_out_rlast = 0; m_axi_out_rvalid = 0;
        s_axi_in_bready = '1;  // all ports ready by default
        s_axi_in_rready = '1;

        // Reset
        aresetn = 0;
        repeat (5) tick();
        aresetn = 1;
        repeat (2) tick();

        // ============================================================
        $display("\n========== IDLE STATE ==========");
        // ============================================================
        check("No bvalid idle", s_axi_in_bvalid, 3'b000);
        check("No rvalid idle", s_axi_in_rvalid, 3'b000);
        check("No wr_done idle", wr_done_pulse, 3'b000);
        check("No rd_done idle", rd_done_pulse, 3'b000);
        check("No wr_len idle p0", wr_done_len[0], 0);
        check("No rd_len idle p0", rd_done_len[0], 0);

        // ============================================================
        $display("\n========== B RESPONSE ROUTING ==========");
        // ============================================================

        // Record: ID 0x05 belongs to port 1
        record_aw(.port(2'd1), .id(6'h05), .len(8'd7));

        // Send B response with ID 0x05
        send_b(.id(6'h05), .resp(2'b00));
        // Check during the valid cycle - need to catch it combinationally
        // Re-send and hold for checking
        tick();
        m_axi_out_bid    = 6'h05;
        m_axi_out_bresp  = 2'b00;
        m_axi_out_bvalid = 1'b1;
        tick();

        check("B route: port0 bvalid", s_axi_in_bvalid[0], 0);
        check("B route: port1 bvalid", s_axi_in_bvalid[1], 1);
        check("B route: port2 bvalid", s_axi_in_bvalid[2], 0);
        check("B route: port1 bid", s_axi_in_bid[1], 6'h05);
        check("B route: port1 bresp", s_axi_in_bresp[1], 2'b00);
        check("B route: wr_done port1", wr_done_pulse[1], 1);
        check("B route: wr_done port0", wr_done_pulse[0], 0);
        check("B route: wr_done_len port1", wr_done_len[1], 8'd7);

        m_axi_out_bvalid = 1'b0;
        tick();

        // ============================================================
        $display("\n========== R RESPONSE ROUTING (single beat) ==========");
        // ============================================================

        // Record: ID 0x0A belongs to port 2
        record_ar(.port(2'd2), .id(6'h0A), .len(8'd3));

        // Send R response
        tick();
        m_axi_out_rid    = 6'h0A;
        m_axi_out_rdata  = 64'hDEAD_BEEF_CAFE_BABE;
        m_axi_out_rresp  = 2'b00;
        m_axi_out_rlast  = 1'b1;
        m_axi_out_rvalid = 1'b1;
        tick();

        check("R route: port0 rvalid", s_axi_in_rvalid[0], 0);
        check("R route: port1 rvalid", s_axi_in_rvalid[1], 0);
        check("R route: port2 rvalid", s_axi_in_rvalid[2], 1);
        check("R route: port2 rid", s_axi_in_rid[2], 6'h0A);
        check("R route: port2 rdata", s_axi_in_rdata[2], 64'hDEAD_BEEF_CAFE_BABE);
        check("R route: port2 rlast", s_axi_in_rlast[2], 1);
        check("R route: rd_done port2", rd_done_pulse[2], 1);
        check("R route: rd_done port0", rd_done_pulse[0], 0);
        check("R route: rd_done_len port2", rd_done_len[2], 8'd3);

        m_axi_out_rvalid = 1'b0;
        tick();

        // ============================================================
        $display("\n========== R MULTI-BEAT BURST ==========");
        // ============================================================

        // Record: ID 0x0B belongs to port 0
        record_ar(.port(2'd0), .id(6'h0B), .len(8'd15));

        // Beat 0 (not last) - should NOT generate rd_done
        tick();
        m_axi_out_rid    = 6'h0B;
        m_axi_out_rdata  = 64'h1111_1111_1111_1111;
        m_axi_out_rresp  = 2'b00;
        m_axi_out_rlast  = 1'b0;
        m_axi_out_rvalid = 1'b1;
        tick();

        check("Multi b0: port0 rvalid", s_axi_in_rvalid[0], 1);
        check("Multi b0: rdata", s_axi_in_rdata[0], 64'h1111_1111_1111_1111);
        check("Multi b0: rd_done (no rlast)", rd_done_pulse[0], 0);
        check("Multi b0: rd_done_len still zero", rd_done_len[0], 0);

        // Beat 1 (last) - should generate rd_done
        m_axi_out_rdata  = 64'h2222_2222_2222_2222;
        m_axi_out_rlast  = 1'b1;
        tick();

        check("Multi b1: port0 rvalid", s_axi_in_rvalid[0], 1);
        check("Multi b1: rdata", s_axi_in_rdata[0], 64'h2222_2222_2222_2222);
        check("Multi b1: rlast", s_axi_in_rlast[0], 1);
        check("Multi b1: rd_done fires", rd_done_pulse[0], 1);
        check("Multi b1: rd_done_len", rd_done_len[0], 8'd15);

        m_axi_out_rvalid = 1'b0;
        tick();

        // ============================================================
        $display("\n========== MULTIPLE IDS DIFFERENT PORTS ==========");
        // ============================================================

        // Record multiple IDs to different ports
        record_aw(.port(2'd0), .id(6'h10), .len(8'd1));
        record_aw(.port(2'd1), .id(6'h11), .len(8'd2));
        record_aw(.port(2'd2), .id(6'h12), .len(8'd3));

        // B response for ID 0x11 (port 1)
        tick();
        m_axi_out_bid    = 6'h11;
        m_axi_out_bresp  = 2'b00;
        m_axi_out_bvalid = 1'b1;
        tick();

        check("MultiID: bid 0x11 -> port1", s_axi_in_bvalid[1], 1);
        check("MultiID: port0 not valid", s_axi_in_bvalid[0], 0);
        check("MultiID: port2 not valid", s_axi_in_bvalid[2], 0);
        check("MultiID: len 0x11", wr_done_len[1], 8'd2);

        // B response for ID 0x12 (port 2)
        m_axi_out_bid = 6'h12;
        tick();

        check("MultiID: bid 0x12 -> port2", s_axi_in_bvalid[2], 1);
        check("MultiID: port0 still not", s_axi_in_bvalid[0], 0);
        check("MultiID: len 0x12", wr_done_len[2], 8'd3);

        // B response for ID 0x10 (port 0)
        m_axi_out_bid = 6'h10;
        tick();

        check("MultiID: bid 0x10 -> port0", s_axi_in_bvalid[0], 1);
        check("MultiID: len 0x10", wr_done_len[0], 8'd1);

        m_axi_out_bvalid = 1'b0;
        tick();

        // ============================================================
        $display("\n========== BACKPRESSURE ==========");
        // ============================================================

        // Record: ID 0x20 belongs to port 1
        record_aw(.port(2'd1), .id(6'h20), .len(8'd9));

        // Port 1 not ready
        s_axi_in_bready = 3'b101;  // port 1 not ready

        tick();
        m_axi_out_bid    = 6'h20;
        m_axi_out_bresp  = 2'b00;
        m_axi_out_bvalid = 1'b1;
        tick();
        tick();

        check("BP: bvalid to port1", s_axi_in_bvalid[1], 1);
        check("BP: bready low", m_axi_out_bready, 0);
        check("BP: wr_done blocked", wr_done_pulse[1], 0);
        check("BP: wr_done_len blocked", wr_done_len[1], 0);

        // Release backpressure
        s_axi_in_bready = 3'b111;
        tick();

        check("BP: bready restored", m_axi_out_bready, 1);
        check("BP: wr_done fires", wr_done_pulse[1], 1);
        check("BP: wr_done_len fires", wr_done_len[1], 8'd9);

        m_axi_out_bvalid = 1'b0;
        tick();

        // ============================================================
        $display("\n========== SIMULTANEOUS AR + AW ISSUE ==========");
        // ============================================================

        // Issue both on same cycle
        tick();
        ar_issue     = 1'b1;
        ar_issue_idx = 2'd0;
        ar_issue_id  = 6'h30;
        ar_issue_len = 8'd4;
        aw_issue     = 1'b1;
        aw_issue_idx = 2'd2;
        aw_issue_id  = 6'h31;
        aw_issue_len = 8'd5;
        tick();
        ar_issue = 1'b0;
        aw_issue = 1'b0;
        tick();

        // Verify R response for ID 0x30 -> port 0
        m_axi_out_rid    = 6'h30;
        m_axi_out_rdata  = 64'hAAAA_AAAA_AAAA_AAAA;
        m_axi_out_rlast  = 1'b1;
        m_axi_out_rvalid = 1'b1;
        tick();

        check("Simul: rid 0x30 -> port0", s_axi_in_rvalid[0], 1);
        check("Simul: rid 0x30 len", rd_done_len[0], 8'd4);
        m_axi_out_rvalid = 1'b0;
        tick();

        // Verify B response for ID 0x31 -> port 2
        m_axi_out_bid    = 6'h31;
        m_axi_out_bvalid = 1'b1;
        tick();

        check("Simul: bid 0x31 -> port2", s_axi_in_bvalid[2], 1);
        check("Simul: bid 0x31 len", wr_done_len[2], 8'd5);
        m_axi_out_bvalid = 1'b0;
        tick();

        // ============================================================
        $display("\n========== LATENCY MEASUREMENT ==========");
        // ============================================================

        // Record AR at a known cycle
        record_ar(.port(2'd1), .id(6'h3A), .len(8'd6));

        // Wait some cycles to create measurable latency
        repeat (10) tick();

        // Send R response with rlast
        s_axi_in_rready = 3'b111;
        tick();
        m_axi_out_rid    = 6'h3A;
        m_axi_out_rdata  = 64'h0;
        m_axi_out_rlast  = 1'b1;
        m_axi_out_rvalid = 1'b1;
        tick();

        // Latency should be non-zero (at least 10+ cycles)
        check("Latency: rd_latency non-zero", (rd_latency_sample[1] > 0) ? 1 : 0, 1);
        check("Latency: rd_done_len", rd_done_len[1], 8'd6);
        $display("  [INFO] rd_latency_sample[1] = %0d cycles", rd_latency_sample[1]);

        m_axi_out_rvalid = 1'b0;
        tick();

        // ============================================================
        $display("\n========== DATA BROADCAST VERIFY ==========");
        // ============================================================

        // All ports should see the same data, only valid differs
        record_ar(.port(2'd1), .id(6'h3B), .len(8'd8));

        tick();
        m_axi_out_rid    = 6'h3B;
        m_axi_out_rdata  = 64'hFEED_FACE_DEAD_BEEF;
        m_axi_out_rresp  = 2'b10;
        m_axi_out_rlast  = 1'b1;
        m_axi_out_rvalid = 1'b1;
        tick();

        check("Broadcast: port0 rdata", s_axi_in_rdata[0], 64'hFEED_FACE_DEAD_BEEF);
        check("Broadcast: port1 rdata", s_axi_in_rdata[1], 64'hFEED_FACE_DEAD_BEEF);
        check("Broadcast: port2 rdata", s_axi_in_rdata[2], 64'hFEED_FACE_DEAD_BEEF);
        check("Broadcast: only port1 valid", s_axi_in_rvalid, 3'b010);
        check("Broadcast: all see rresp", s_axi_in_rresp[0], 2'b10);
        check("Broadcast: rd_done_len port1", rd_done_len[1], 8'd8);

        m_axi_out_rvalid = 1'b0;
        tick();

        // ============================================================
        $display("\n==========================================");
        $display("  RESULTS: %0d/%0d passed, %0d failed", pass_count, test_count, fail_count);
        $display("==========================================\n");

        repeat (5) tick();
        $finish;
    end

endmodule
