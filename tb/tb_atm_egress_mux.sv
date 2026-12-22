`timescale 1ns / 1ps

import atm_pkg::*;

module tb_atm_egress_mux;

    localparam int CLK_PERIOD = 10;
    localparam int ID_W   = atm_pkg::ID_W;
    localparam int ADDR_W = atm_pkg::ADDR_W;
    localparam int N_INGRESS = atm_pkg::N_INGRESS;

    // Clock for timing (mux is combinational but useful for sequencing)
    logic aclk = 0;
    always #(CLK_PERIOD/2) aclk = ~aclk;

    // Inputs
    logic ctrl_enable;
    
    logic aw_admit_ok;
    logic aw_grant_valid;
    aw_req_t aw_grant_meta;
    logic [3:0] mapped_awqos;

    logic ar_admit_ok;
    logic ar_grant_valid;
    ar_req_t ar_grant_meta;
    logic [3:0] mapped_arqos;

    logic m_axi_out_awready;
    logic m_axi_out_arready;
    logic wsteer_ready;

    // Outputs
    logic [N_INGRESS-1:0] aw_req_taken;
    logic [N_INGRESS-1:0] ar_req_taken;

    logic [ID_W-1:0] m_axi_out_awid;
    logic [ADDR_W-1:0] m_axi_out_awaddr;
    logic [7:0] m_axi_out_awlen;
    logic [2:0] m_axi_out_awsize;
    logic [1:0] m_axi_out_awburst;
    logic [3:0] m_axi_out_awqos;
    logic m_axi_out_awvalid;

    logic [ID_W-1:0] m_axi_out_arid;
    logic [ADDR_W-1:0] m_axi_out_araddr;
    logic [7:0] m_axi_out_arlen;
    logic [2:0] m_axi_out_arsize;
    logic [1:0] m_axi_out_arburst;
    logic [3:0] m_axi_out_arqos;
    logic m_axi_out_arvalid;

    // Test tracking
    int test_count = 0;
    int pass_count = 0;
    int fail_count = 0;

    // DUT
    atm_egress_mux dut (.*);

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

    task automatic init_defaults;
        begin
            ctrl_enable       = 0;
            aw_admit_ok       = 0;
            aw_grant_valid    = 0;
            ar_admit_ok       = 0;
            ar_grant_valid    = 0;
            m_axi_out_awready = 0;
            m_axi_out_arready = 0;
            wsteer_ready      = 0;
            mapped_awqos      = 4'h0;
            mapped_arqos      = 4'h0;
            aw_grant_meta     = '0;
            ar_grant_meta     = '0;
        end
    endtask

    initial begin
        init_defaults();
        #(CLK_PERIOD);

        // ============================================================
        $display("\n========== CTRL DISABLED BLOCKS ALL HANDSHAKES ==========");
        // ============================================================
        ctrl_enable = 0;
        aw_grant_meta = '{src_port: 2'd1, id: 6'h11, addr: 32'h1111_0000,
                          len: 8'h04, size: 3'b011, burst: 2'b01, qos_in: 4'h0};
        ar_grant_meta = '{src_port: 2'd2, id: 6'h22, addr: 32'h2222_0000,
                          len: 8'h08, size: 3'b010, burst: 2'b01, qos_in: 4'h0};
        aw_grant_valid    = 1;
        aw_admit_ok       = 1;
        ar_grant_valid    = 1;
        ar_admit_ok       = 1;
        m_axi_out_awready = 1;
        m_axi_out_arready = 1;
        mapped_awqos      = 4'h5;
        mapped_arqos      = 4'hA;
        wsteer_ready      = 1;
        #1;

        check("CTRL disable blocks AWVALID", m_axi_out_awvalid, 1'b0);
        check("CTRL disable blocks ARVALID", m_axi_out_arvalid, 1'b0);
        check("CTRL disable blocks AW taken", aw_req_taken, '0);
        check("CTRL disable blocks AR taken", ar_req_taken, '0);

        // Address/QoS path is combinational passthrough independent of enable.
        check("AW payload still driven", m_axi_out_awaddr, 32'h1111_0000);
        check("AR payload still driven", m_axi_out_araddr, 32'h2222_0000);
        check("AW QoS still driven", m_axi_out_awqos, 4'h5);
        check("AR QoS still driven", m_axi_out_arqos, 4'hA);

        // New AW gating input should block only AW when low.
        ctrl_enable       = 1;
        wsteer_ready      = 0;
        #1;
        check("wsteer low blocks AWVALID", m_axi_out_awvalid, 1'b0);
        check("wsteer low does not block ARVALID", m_axi_out_arvalid, 1'b1);
        check("wsteer low blocks AW taken", aw_req_taken, '0);
        check("wsteer low does not block AR taken", ar_req_taken, 3'b100);

        wsteer_ready      = 1;
        #1;
        check("wsteer high restores AWVALID", m_axi_out_awvalid, 1'b1);
        check("wsteer high restores AW taken", aw_req_taken, 3'b010);
        
        // ============================================================
        $display("\n========== NO GRANT -> NO VALID ==========");
        // ============================================================
        ctrl_enable    = 1;
        wsteer_ready   = 1;
        aw_grant_valid = 0; aw_admit_ok = 1;
        ar_grant_valid = 0; ar_admit_ok = 1;
        #1;
        check("AW no grant: awvalid", m_axi_out_awvalid, 0);
        check("AR no grant: arvalid", m_axi_out_arvalid, 0);
        check("AW no grant: taken", aw_req_taken, 3'b000);
        check("AR no grant: taken", ar_req_taken, 3'b000);

        // ============================================================
        $display("\n========== GRANT BUT NOT ADMITTED ==========");
        // ============================================================
        aw_grant_valid = 1;
        aw_admit_ok    = 0;
        ar_grant_valid = 1;
        ar_admit_ok    = 0;
        #1;

        check("AW not admitted: awvalid", m_axi_out_awvalid, 1'b0);
        check("AR not admitted: arvalid", m_axi_out_arvalid, 1'b0);
        check("AW not admitted: taken", aw_req_taken, '0);
        check("AR not admitted: taken", ar_req_taken, '0);

        // ============================================================
        $display("\n========== AW METADATA PASSTHROUGH ==========");
        // ============================================================
        aw_grant_meta = '{src_port: 2'd1, id: 6'h1A, addr: 32'hCAFE_0000,
                          len: 8'h0F, size: 3'b011, burst: 2'b01, qos_in: 4'h0};
        mapped_awqos = 4'h9;
        aw_grant_valid = 1;
        aw_admit_ok = 1;
        wsteer_ready = 1;
        m_axi_out_awready = 0;
        #1;

        check("AW id", m_axi_out_awid, 6'h1A);
        check("AW addr", m_axi_out_awaddr, 32'hCAFE_0000);
        check("AW len", m_axi_out_awlen, 8'h0F);
        check("AW size", m_axi_out_awsize, 3'b011);
        check("AW burst", m_axi_out_awburst, 2'b01);
        check("AW qos from mapper", m_axi_out_awqos, 4'h9);
        check("AW valid", m_axi_out_awvalid, 1);

        wsteer_ready = 0;
        #1;
        check("AW blocked by wsteer_ready low", m_axi_out_awvalid, 0);
        wsteer_ready = 1;
        #1;
        check("AW re-enabled by wsteer_ready high", m_axi_out_awvalid, 1);

        // ============================================================
        $display("\n========== AR METADATA PASSTHROUGH ==========");
        // ============================================================
        ar_grant_meta = '{src_port: 2'd2, id: 6'h3F, addr: 32'hDEAD_BEEF,
                          len: 8'h03, size: 3'b010, burst: 2'b01, qos_in: 4'h0};
        mapped_arqos = 4'hB;
        ar_grant_valid = 1;
        ar_admit_ok = 1;
        m_axi_out_arready = 0;
        #1;

        check("AR id", m_axi_out_arid, 6'h3F);
        check("AR addr", m_axi_out_araddr, 32'hDEAD_BEEF);
        check("AR len", m_axi_out_arlen, 8'h03);
        check("AR size", m_axi_out_arsize, 3'b010);
        check("AR burst", m_axi_out_arburst, 2'b01);
        check("AR qos from mapper", m_axi_out_arqos, 4'hB);
        check("AR valid", m_axi_out_arvalid, 1);

        // ============================================================
        $display("\n========== AW TAKEN DECODE ==========");
        // ============================================================

        // Port 1 wins, ready asserted -> taken[1] fires
        aw_grant_meta.src_port = 2'd1;
        aw_grant_valid = 1; aw_admit_ok = 1; wsteer_ready = 1;
        m_axi_out_awready = 1;
        #1;
        check("AW taken port1", aw_req_taken, 3'b010);

        // Ready deasserted -> no taken
        m_axi_out_awready = 0;
        #1;
        check("AW taken cleared no ready", aw_req_taken, 3'b000);

        // wsteer_ready deasserted -> no AW taken even when ready
        wsteer_ready = 0;
        m_axi_out_awready = 1;
        #1;
        check("AW taken blocked by wsteer_ready", aw_req_taken, 3'b000);
        wsteer_ready = 1;

        // Port 0 wins
        aw_grant_meta.src_port = 2'd0;
        m_axi_out_awready = 1;
        #1;
        check("AW taken port0", aw_req_taken, 3'b001);

        // Port 2 wins
        aw_grant_meta.src_port = 2'd2;
        #1;
        check("AW taken port2", aw_req_taken, 3'b100);
        
        // Invalid source port for N_INGRESS=3 should not assert any taken bit.
        aw_grant_meta.src_port = 2'd3;
        #1;
        check("AW invalid src_port blocked", aw_req_taken, '0);

        // ============================================================
        $display("\n========== AR TAKEN DECODE ==========");
        // ============================================================

        ar_grant_meta.src_port = 2'd0;
        ar_grant_valid = 1; ar_admit_ok = 1;
        m_axi_out_arready = 1;
        #1;
        check("AR taken port0", ar_req_taken, 3'b001);

        ar_grant_meta.src_port = 2'd2;
        #1;
        check("AR taken port2", ar_req_taken, 3'b100);

        // Not admitted -> no taken even with ready
        ar_admit_ok = 0;
        #1;
        check("AR taken blocked by admit", ar_req_taken, 3'b000);

        // Not granted -> no taken
        ar_admit_ok = 1;
        ar_grant_valid = 0;
        #1;
        check("AR taken blocked by no grant", ar_req_taken, 3'b000);
        
        ar_grant_valid     = 1;
        ar_grant_meta.src_port = 2'd3;
        #1;
        check("AR invalid src_port blocked", ar_req_taken, '0);

        // ============================================================
        $display("\n========== ENABLE DROPS TAKEN IMMEDIATELY ==========");
        // ============================================================
        aw_grant_meta.src_port = 2'd1;
        ar_grant_meta.src_port = 2'd2;
        aw_grant_valid         = 1;
        aw_admit_ok            = 1;
        ar_grant_valid         = 1;
        ar_admit_ok            = 1;
        m_axi_out_awready      = 1;
        m_axi_out_arready      = 1;
        ctrl_enable            = 1;
        #1;
        check("Enable on -> AW taken", aw_req_taken, 3'b010);
        check("Enable on -> AR taken", ar_req_taken, 3'b100);

        ctrl_enable = 0;
        #1;
        check("Enable off -> AW valid low", m_axi_out_awvalid, 1'b0);
        check("Enable off -> AR valid low", m_axi_out_arvalid, 1'b0);
        check("Enable off -> AW taken low", aw_req_taken, '0);
        check("Enable off -> AR taken low", ar_req_taken, '0);

        // ============================================================
        $display("\n========== SIMULTANEOUS AW + AR ==========");
        // ============================================================
        ctrl_enable = 1;
        aw_grant_meta = '{src_port: 2'd0, id: 6'h01, addr: 32'h1000_0000,
                          len: 8'h00, size: 3'b011, burst: 2'b01, qos_in: 4'h0};
        ar_grant_meta = '{src_port: 2'd2, id: 6'h02, addr: 32'h2000_0000,
                          len: 8'h07, size: 3'b011, burst: 2'b01, qos_in: 4'h0};
        aw_grant_valid = 1; aw_admit_ok = 1; wsteer_ready = 1; m_axi_out_awready = 1;
        ar_grant_valid = 1; ar_admit_ok = 1; m_axi_out_arready = 1;
        mapped_awqos = 4'h1;
        mapped_arqos = 4'h2;
        #1;

        check("Simul AW valid", m_axi_out_awvalid, 1);
        check("Simul AR valid", m_axi_out_arvalid, 1);
        check("Simul AW addr", m_axi_out_awaddr, 32'h1000_0000);
        check("Simul AR addr", m_axi_out_araddr, 32'h2000_0000);
        check("Simul AW taken", aw_req_taken, 3'b001);
        check("Simul AR taken", ar_req_taken, 3'b100);
        check("Simul AW qos", m_axi_out_awqos, 4'h1);
        check("Simul AR qos", m_axi_out_arqos, 4'h2);

        // ============================================================
        $display("\n==========================================");
        $display("  RESULTS: %0d/%0d passed, %0d failed", pass_count, test_count, fail_count);
        $display("==========================================\n");

        $finish;
    end

endmodule
