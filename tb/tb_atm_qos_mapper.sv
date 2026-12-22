`timescale 1ns / 1ps

import atm_pkg::*;

module tb_atm_qos_mapper;

    localparam int N_INGRESS = atm_pkg::N_INGRESS;

    // Inputs
    logic qos_override_en;
    logic [1:0] aw_grant_idx;
    aw_req_t aw_grant_meta;
    logic [3:0] awqos_values [N_INGRESS-1:0];
    logic [1:0] ar_grant_idx;
    ar_req_t ar_grant_meta;
    logic [3:0] arqos_values [N_INGRESS-1:0];

    // Outputs
    logic [3:0] mapped_awqos;
    logic [3:0] mapped_arqos;

    // Test tracking
    int test_count = 0;
    int pass_count = 0;
    int fail_count = 0;

    // DUT
    atm_qos_mapper dut (.*);

    task automatic check(input string name, input logic [3:0] got, input logic [3:0] exp);
        test_count++;
        if (got === exp) begin
            pass_count++;
            $display("[PASS] %s: got 0x%0h", name, got);
        end else begin
            fail_count++;
            $display("[FAIL] %s: got 0x%0h, expected 0x%0h", name, got, exp);
        end
    endtask

    initial begin
        // Setup: per-port override values
        arqos_values[0] = 4'hA;
        arqos_values[1] = 4'hB;
        arqos_values[2] = 4'hC;
        awqos_values[0] = 4'hD;
        awqos_values[1] = 4'hE;
        awqos_values[2] = 4'hF;

        // Metadata with incoming QoS
        ar_grant_meta = '{src_port: 2'd0, id: 6'd0, addr: 32'h0,
                          len: 8'd0, size: 3'b011, burst: 2'b01, qos_in: 4'h3};
        aw_grant_meta = '{src_port: 2'd0, id: 6'd0, addr: 32'h0,
                          len: 8'd0, size: 3'b011, burst: 2'b01, qos_in: 4'h7};

        // ============================================================
        $display("\n========== PASS-THROUGH MODE ==========");
        // ============================================================
        qos_override_en = 0;
        ar_grant_idx = 2'd0;
        aw_grant_idx = 2'd0;
        #1;

        check("AR pass-through port0", mapped_arqos, 4'h3);
        check("AW pass-through port0", mapped_awqos, 4'h7);

        // Change metadata QoS
        ar_grant_meta.qos_in = 4'h5;
        aw_grant_meta.qos_in = 4'h9;
        #1;

        check("AR pass-through updated", mapped_arqos, 4'h5);
        check("AW pass-through updated", mapped_awqos, 4'h9);

        // Different port index - still pass-through
        ar_grant_idx = 2'd2;
        aw_grant_idx = 2'd1;
        #1;

        check("AR pass-through port2", mapped_arqos, 4'h5);
        check("AW pass-through port1", mapped_awqos, 4'h9);

        // ============================================================
        $display("\n========== OVERRIDE MODE ==========");
        // ============================================================
        qos_override_en = 1;

        // Port 0
        ar_grant_idx = 2'd0;
        aw_grant_idx = 2'd0;
        #1;

        check("AR override port0", mapped_arqos, 4'hA);
        check("AW override port0", mapped_awqos, 4'hD);

        // Port 1
        ar_grant_idx = 2'd1;
        aw_grant_idx = 2'd1;
        #1;

        check("AR override port1", mapped_arqos, 4'hB);
        check("AW override port1", mapped_awqos, 4'hE);

        // Port 2
        ar_grant_idx = 2'd2;
        aw_grant_idx = 2'd2;
        #1;

        check("AR override port2", mapped_arqos, 4'hC);
        check("AW override port2", mapped_awqos, 4'hF);

        // Mixed: AR port0, AW port2
        ar_grant_idx = 2'd0;
        aw_grant_idx = 2'd2;
        #1;

        check("AR override port0 mixed", mapped_arqos, 4'hA);
        check("AW override port2 mixed", mapped_awqos, 4'hF);

        // ============================================================
        $display("\n========== OVERRIDE TOGGLE ==========");
        // ============================================================

        // Start with override on
        qos_override_en = 1;
        ar_grant_idx = 2'd1;
        aw_grant_idx = 2'd1;
        ar_grant_meta.qos_in = 4'h2;
        aw_grant_meta.qos_in = 4'h4;
        #1;

        check("Override on: AR", mapped_arqos, 4'hB);
        check("Override on: AW", mapped_awqos, 4'hE);

        // Toggle off - should revert to pass-through
        qos_override_en = 0;
        #1;

        check("Override off: AR reverts", mapped_arqos, 4'h2);
        check("Override off: AW reverts", mapped_awqos, 4'h4);

        // ============================================================
        $display("\n==========================================");
        $display("  RESULTS: %0d/%0d passed, %0d failed", pass_count, test_count, fail_count);
        $display("==========================================\n");

        $finish;
    end

endmodule
