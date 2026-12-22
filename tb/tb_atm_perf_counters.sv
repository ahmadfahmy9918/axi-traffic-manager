`timescale 1ns / 1ps

import atm_pkg::*;

module tb_atm_perf_counters;

    localparam int CLK_PERIOD = 10;
    localparam int N_INGRESS = atm_pkg::N_INGRESS;
    localparam int CNT_W = atm_pkg::CNT_W;
    localparam int DATA_W = atm_pkg::DATA_W;
    localparam int LAT_W = atm_pkg::LAT_W;

    // Clock and reset
    logic aclk = 0;
    logic aresetn = 0;
    always #(CLK_PERIOD/2) aclk = ~aclk;

    // Inputs
    logic clear_counters;
    logic exp_active;
    logic [N_INGRESS-1:0] rd_issue;
    logic [N_INGRESS-1:0] wr_issue;
    logic [N_INGRESS-1:0] rd_done_pulse;
    logic [N_INGRESS-1:0] wr_done_pulse;
    logic [N_INGRESS-1:0] stall_arb;
    logic [N_INGRESS-1:0] stall_admit;
    logic [LAT_W-1:0] rd_latency_sample [N_INGRESS-1:0];
    logic [LAT_W-1:0] wr_latency_sample [N_INGRESS-1:0];
    logic [7:0] rd_done_len [N_INGRESS-1:0];
    logic [7:0] wr_done_len [N_INGRESS-1:0];

    // Outputs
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
    logic [CNT_W-1:0] lat_bin0 [N_INGRESS-1:0];
    logic [CNT_W-1:0] lat_bin1 [N_INGRESS-1:0];
    logic [CNT_W-1:0] lat_bin2 [N_INGRESS-1:0];
    logic [CNT_W-1:0] lat_bin3 [N_INGRESS-1:0];

    // Test tracking
    int test_count = 0;
    int pass_count = 0;
    int fail_count = 0;

    // DUT
    atm_perf_counters dut (.*);

    //=========================================================================
    //=========================================================================
    // Race-free timing convention: every drive and every check happens 1 ns
    // after a rising edge, so results do not depend on simulator event order.
    //=========================================================================
    task automatic tick(); @(posedge aclk); #1; endtask


    task automatic check(input string name, input logic [31:0] got, input logic [31:0] exp);
        test_count++;
        if (got === exp) begin
            pass_count++;
            $display("[PASS] %s: got %0d", name, got);
        end else begin
            fail_count++;
            $display("[FAIL] %s: got %0d, expected %0d", name, got, exp);
        end
    endtask

    //=========================================================================
    // Pulse a signal for one cycle
    //=========================================================================
    task automatic pulse(ref logic [N_INGRESS-1:0] sig, input int port);
        tick();
        sig[port] = 1'b1;
        tick();
        sig[port] = 1'b0;
    endtask

    //=========================================================================
    // Clear all inputs
    //=========================================================================
    task automatic clear_inputs();
        rd_issue = '0;
        wr_issue = '0;
        rd_done_pulse = '0;
        wr_done_pulse = '0;
        stall_arb = '0;
        stall_admit = '0;
        for (int i = 0; i < N_INGRESS; i++) begin
            rd_latency_sample[i] = '0;
            wr_latency_sample[i] = '0;
            rd_done_len[i] = '0;
            wr_done_len[i] = '0;
        end
    endtask

    //=========================================================================
    // Stimulus
    //=========================================================================
    initial begin
        // Init
        clear_counters = 0;
        exp_active = 0;
        clear_inputs();

        // Reset
        aresetn = 0;
        repeat (5) tick();
        aresetn = 1;
        repeat (2) tick();
        exp_active = 1'b1;

        // ============================================================
        $display("\n========== RESET CHECKS ==========");
        // ============================================================
        check("issued_rd_count[0] reset", issued_rd_count[0], 0);
        check("issued_wr_count[0] reset", issued_wr_count[0], 0);
        check("comp_rd_count[0] reset", comp_rd_count[0], 0);
        check("comp_wr_count[0] reset", comp_wr_count[0], 0);
        check("byte_rd_count[0] reset", byte_rd_count[0], 0);
        check("byte_wr_count[0] reset", byte_wr_count[0], 0);
        check("stall_arb_count[0] reset", stall_arb_count[0], 0);
        check("stall_admit_count[0] reset", stall_admit_count[0], 0);
        check("lat_sum[0] reset", lat_sum[0], 0);
        check("max_latency[0] reset", max_latency[0], 0);
        check("lat_bin0[0] reset", lat_bin0[0], 0);
        check("lat_bin1[0] reset", lat_bin1[0], 0);
        check("lat_bin2[0] reset", lat_bin2[0], 0);
        check("lat_bin3[0] reset", lat_bin3[0], 0);

        // ============================================================
        $display("\n========== ISSUE COUNTERS ==========");
        // ============================================================

        // 3 read issues on port 0
        pulse(rd_issue, 0);
        pulse(rd_issue, 0);
        pulse(rd_issue, 0);
        tick();
        check("issued_rd_count[0] after 3", issued_rd_count[0], 3);
        check("issued_rd_count[1] still 0", issued_rd_count[1], 0);

        // 2 write issues on port 1
        pulse(wr_issue, 1);
        pulse(wr_issue, 1);
        tick();
        check("issued_wr_count[1] after 2", issued_wr_count[1], 2);
        check("issued_wr_count[0] still 0", issued_wr_count[0], 0);

        // 1 read issue on port 2
        pulse(rd_issue, 2);
        tick();
        check("issued_rd_count[2] after 1", issued_rd_count[2], 1);

        // ============================================================
        $display("\n========== COMPLETION COUNTERS ==========");
        // ============================================================

        pulse(rd_done_pulse, 0);
        pulse(rd_done_pulse, 0);
        tick();
        check("comp_rd_count[0] after 2", comp_rd_count[0], 2);

        pulse(wr_done_pulse, 1);
        tick();
        check("comp_wr_count[1] after 1", comp_wr_count[1], 1);

        // ============================================================
        $display("\n========== BYTE COUNTERS ==========");
        // ============================================================

        // Each rd_done adds DATA_W/8 = 8 bytes
        // Port 0 already has 2 rd_done from above
        check("byte_rd_count[0] after 2 done", byte_rd_count[0], 2 * (DATA_W/8));

        pulse(wr_done_pulse, 2);
        pulse(wr_done_pulse, 2);
        pulse(wr_done_pulse, 2);
        tick();
        check("byte_wr_count[2] after 3 done", byte_wr_count[2], 3 * (DATA_W/8));

        // Variable burst length accounting
        tick();
        rd_done_len[0] = 8'd3;   // 4 beats
        rd_done_pulse[0] = 1'b1;
        tick();
        rd_done_pulse[0] = 1'b0;
        rd_done_len[0] = '0;
        tick();
        check("byte_rd_count[0] adds 4-beat burst", byte_rd_count[0], (2 * (DATA_W/8)) + (4 * (DATA_W/8)));

        tick();
        wr_done_len[2] = 8'd1;   // 2 beats
        wr_done_pulse[2] = 1'b1;
        tick();
        wr_done_pulse[2] = 1'b0;
        wr_done_len[2] = '0;
        tick();
        check("byte_wr_count[2] adds 2-beat burst", byte_wr_count[2], (3 * (DATA_W/8)) + (2 * (DATA_W/8)));

        // ============================================================
        $display("\n========== STALL COUNTERS ==========");
        // ============================================================

        // Hold stall_arb high for 5 cycles on port 0
        tick();
        stall_arb[0] = 1'b1;
        repeat (5) tick();
        stall_arb[0] = 1'b0;
        tick();
        check("stall_arb_count[0] after 5 cycles", stall_arb_count[0], 5);
        check("stall_arb_count[1] still 0", stall_arb_count[1], 0);

        // Hold stall_admit high for 3 cycles on port 2
        tick();
        stall_admit[2] = 1'b1;
        repeat (3) tick();
        stall_admit[2] = 1'b0;
        tick();
        check("stall_admit_count[2] after 3 cycles", stall_admit_count[2], 3);

        // ============================================================
        $display("\n========== LATENCY SUM ==========");
        // ============================================================

        // Send rd_done with latency sample of 10 on port 1
        tick();
        rd_latency_sample[1] = 32'd10;
        rd_done_pulse[1] = 1'b1;
        tick();
        rd_done_pulse[1] = 1'b0;
        tick();
        check("lat_sum[1] after sample=10", lat_sum[1], 10);

        // Another done with latency 25
        tick();
        rd_latency_sample[1] = 32'd25;
        rd_done_pulse[1] = 1'b1;
        tick();
        rd_done_pulse[1] = 1'b0;
        tick();
        check("lat_sum[1] after sample=25", lat_sum[1], 35);

        // Another done with latency 5
        tick();
        rd_latency_sample[1] = 32'd5;
        rd_done_pulse[1] = 1'b1;
        tick();
        rd_done_pulse[1] = 1'b0;
        tick();
        check("lat_sum[1] after sample=5", lat_sum[1], 40);

        // ============================================================
        $display("\n========== MAX LATENCY ==========");
        // ============================================================

        // Max should be 25 from the samples above (10, 25, 5)
        check("max_latency[1] is 25", max_latency[1], 25);

        // New sample higher than max
        tick();
        rd_latency_sample[1] = 32'd100;
        rd_done_pulse[1] = 1'b1;
        tick();
        rd_done_pulse[1] = 1'b0;
        tick();
        check("max_latency[1] updated to 100", max_latency[1], 100);

        // New sample lower than max - should NOT update
        tick();
        rd_latency_sample[1] = 32'd50;
        rd_done_pulse[1] = 1'b1;
        tick();
        rd_done_pulse[1] = 1'b0;
        tick();
        check("max_latency[1] stays 100", max_latency[1], 100);

        // ============================================================
        $display("\n========== LATENCY HISTOGRAM ==========");
        // ============================================================

        tick();
        rd_latency_sample[2] = 32'd4;
        rd_done_pulse[2] = 1'b1;
        tick();
        rd_done_pulse[2] = 1'b0;
        tick();
        check("lat_bin0[2] after sample=4", lat_bin0[2], 1);

        tick();
        rd_latency_sample[2] = 32'd16;
        rd_done_pulse[2] = 1'b1;
        tick();
        rd_done_pulse[2] = 1'b0;
        tick();
        check("lat_bin1[2] after sample=16", lat_bin1[2], 1);

        tick();
        rd_latency_sample[2] = 32'd64;
        rd_done_pulse[2] = 1'b1;
        tick();
        rd_done_pulse[2] = 1'b0;
        tick();
        check("lat_bin2[2] after sample=64", lat_bin2[2], 1);

        tick();
        rd_latency_sample[2] = 32'd65;
        rd_done_pulse[2] = 1'b1;
        tick();
        rd_done_pulse[2] = 1'b0;
        tick();
        check("lat_bin3[2] after sample=65", lat_bin3[2], 1);

        // ============================================================
        $display("\n========== PORT ISOLATION ==========");
        // ============================================================

        // Verify port 0 and 2 counters weren't affected by port 1 activity
        check("issued_rd_count[0] unchanged", issued_rd_count[0], 3);
        check("lat_sum[0] still 0", lat_sum[0], 0);
        check("max_latency[0] still 0", max_latency[0], 0);
        check("issued_wr_count[2] still 0", issued_wr_count[2], 0);

        // ============================================================
        $display("\n========== SIMULTANEOUS EVENTS ==========");
        // ============================================================

        // Issue and done on same cycle, different ports
        tick();
        rd_issue[0] = 1'b1;
        wr_issue[2] = 1'b1;
        rd_done_pulse[1] = 1'b1;
        rd_latency_sample[1] = 32'd7;
        tick();
        rd_issue[0] = 1'b0;
        wr_issue[2] = 1'b0;
        rd_done_pulse[1] = 1'b0;
        tick();

        check("Simul: issued_rd_count[0] +1", issued_rd_count[0], 4);
        check("Simul: issued_wr_count[2] +1", issued_wr_count[2], 1);
        check("Simul: lat_sum[1] +7", lat_sum[1], 197);  // 190 + 7

        // ============================================================
        $display("\n========== CLEAR COUNTERS ==========");
        // ============================================================

        tick();
        clear_counters = 1'b1;
        tick();
        clear_counters = 1'b0;
        tick();

        check("Clear: issued_rd_count[0]", issued_rd_count[0], 0);
        check("Clear: issued_wr_count[1]", issued_wr_count[1], 0);
        check("Clear: comp_rd_count[0]", comp_rd_count[0], 0);
        check("Clear: byte_rd_count[0]", byte_rd_count[0], 0);
        check("Clear: stall_arb_count[0]", stall_arb_count[0], 0);
        check("Clear: stall_admit_count[2]", stall_admit_count[2], 0);
        check("Clear: lat_sum[1]", lat_sum[1], 0);
        check("Clear: max_latency[1]", max_latency[1], 0);
        check("Clear: lat_bin0[2]", lat_bin0[2], 0);
        check("Clear: lat_bin1[2]", lat_bin1[2], 0);
        check("Clear: lat_bin2[2]", lat_bin2[2], 0);
        check("Clear: lat_bin3[2]", lat_bin3[2], 0);

        // Verify counters work again after clear
        pulse(rd_issue, 0);
        tick();
        check("Post-clear: issued_rd_count[0]", issued_rd_count[0], 1);
        
        // ============================================================
        $display("\n========== EXP_ACTIVE GATING ==========");
        // ============================================================
        tick();
        clear_counters = 1'b1;
        tick();
        clear_counters = 1'b0;
        tick();
        
        exp_active = 1'b0;
        pulse(rd_issue, 0);
        tick();
        check("exp_active=0 blocks issued_rd_count[0]", issued_rd_count[0], 0);

        exp_active = 1'b1;
        pulse(rd_issue, 0);
        tick();
        check("exp_active=1 allows issued_rd_count[0]", issued_rd_count[0], 1);

        tick();
        exp_active = 1'b0;
        rd_latency_sample[0] = 32'd9;
        rd_done_len[0] = 8'd2;
        rd_done_pulse[0] = 1'b1;
        tick();
        rd_done_pulse[0] = 1'b0;
        tick();
        check("exp_active=0 blocks comp_rd_count[0]", comp_rd_count[0], 0);
        check("exp_active=0 blocks byte_rd_count[0]", byte_rd_count[0], 0);
        check("exp_active=0 blocks lat_bin1[0]", lat_bin1[0], 0);

        exp_active = 1'b1;
        rd_done_len[0] = '0;

        // ============================================================
        $display("\n==========================================");
        $display("  RESULTS: %0d/%0d passed, %0d failed", pass_count, test_count, fail_count);
        $display("==========================================\n");

        repeat (5) tick();
        $finish;
    end

endmodule