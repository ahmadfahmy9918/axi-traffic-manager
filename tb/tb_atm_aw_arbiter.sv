`timescale 1ns / 1ps

import atm_pkg::*;

module tb_atm_aw_arbiter;

    localparam int CLK_PERIOD = 10;
    localparam int N_INGRESS = atm_pkg::N_INGRESS;

    // Clock and reset
    logic aclk = 0;
    logic aresetn = 0;
    always #(CLK_PERIOD/2) aclk = ~aclk;

    // Inputs
    logic aw_mode;
    logic [2:0] priority_cfg;
    logic [N_INGRESS-1:0] enable_mask;
    logic [31:0] aging_thresh;
    logic grant_taken;
    logic [N_INGRESS-1:0] aw_req_valid;
    aw_req_t [N_INGRESS-1:0] aw_req_meta;

    // Outputs
    logic aw_grant_valid;
    logic [1:0] aw_grant_idx;
    aw_req_t aw_grant_meta;

    // Test tracking
    int test_count = 0;
    int pass_count = 0;
    int fail_count = 0;
    int cyc;

    // DUT
    atm_aw_arbiter dut (.*);
    //=========================================================================
    // Race-free timing convention: every drive and every check happens 1 ns
    // after a rising edge, so results do not depend on simulator event order.
    //=========================================================================
    task automatic tick(); @(posedge aclk); #1; endtask



    //=========================================================================
    // Check helper
    //=========================================================================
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
    // Pulse grant_taken for one cycle
    //=========================================================================
    task automatic take_grant();
        tick();
        grant_taken = 1'b1;
        tick();
        grant_taken = 1'b0;
    endtask

    //=========================================================================
    // Set up metadata with unique addr per port for easy identification
    //=========================================================================
    task automatic setup_meta();
        for (int i = 0; i < N_INGRESS; i++) begin
            aw_req_meta[i].src_port = i[1:0];
            aw_req_meta[i].id      = i[5:0];
            aw_req_meta[i].addr    = 32'hA000_0000 + i * 32'h1000;
            aw_req_meta[i].len     = 8'd0;
            aw_req_meta[i].size    = 3'b011;
            aw_req_meta[i].burst   = 2'b01;
            aw_req_meta[i].qos_in  = i[3:0];
        end
    endtask

    //=========================================================================
    // Stimulus
    //=========================================================================
    initial begin
        // Init
        aw_mode = 0;
        priority_cfg = 3'd0;
        enable_mask = 3'b111;
        aging_thresh = 32'd0;
        grant_taken = 0;
        aw_req_valid = 3'b000;
        setup_meta();

        // Reset
        aresetn = 0;
        repeat (5) tick();
        aresetn = 1;
        repeat (2) tick();

        // ============================================================
        $display("\n========== NO REQUESTORS ==========");
        // ============================================================
        aw_req_valid = 3'b000;
        tick();
        check("No requests -> no grant", aw_grant_valid, 0);

        // ============================================================
        $display("\n========== FIXED PRIORITY: cfg=0 (0>1>2) ==========");
        // ============================================================
        aw_mode = 0;
        priority_cfg = 3'd0;

        // All three request
        aw_req_valid = 3'b111;
        tick();
        check("FP cfg0 all req: winner", aw_grant_idx, 0);
        check("FP cfg0 all req: valid", aw_grant_valid, 1);
        check("FP cfg0 all req: meta addr", aw_grant_meta.addr, 32'hA000_0000);

        // Only port 1 and 2 request
        aw_req_valid = 3'b110;
        tick();
        check("FP cfg0 1+2 req: winner", aw_grant_idx, 1);

        // Only port 2 requests
        aw_req_valid = 3'b100;
        tick();
        check("FP cfg0 only 2: winner", aw_grant_idx, 2);

        // Only port 0 requests
        aw_req_valid = 3'b001;
        tick();
        check("FP cfg0 only 0: winner", aw_grant_idx, 0);

        // ============================================================
        $display("\n========== FIXED PRIORITY: cfg=1 (0>2>1) ==========");
        // ============================================================
        priority_cfg = 3'd1;

        aw_req_valid = 3'b111;
        tick();
        check("FP cfg1 all req: winner", aw_grant_idx, 0);

        aw_req_valid = 3'b110;
        tick();
        check("FP cfg1 1+2 req: winner", aw_grant_idx, 2);

        aw_req_valid = 3'b010;
        tick();
        check("FP cfg1 only 1: winner", aw_grant_idx, 1);

        // ============================================================
        $display("\n========== FIXED PRIORITY: cfg=2 (1>0>2) ==========");
        // ============================================================
        priority_cfg = 3'd2;

        aw_req_valid = 3'b111;
        tick();
        check("FP cfg2 all req: winner", aw_grant_idx, 1);

        aw_req_valid = 3'b101;
        tick();
        check("FP cfg2 0+2 req: winner", aw_grant_idx, 0);

        // ============================================================
        $display("\n========== ENABLE MASK ==========");
        // ============================================================
        priority_cfg = 3'd0;

        // All request, but port 0 disabled
        aw_req_valid = 3'b111;
        enable_mask = 3'b110;
        tick();
        check("Mask disable 0: winner", aw_grant_idx, 1);

        // All request, but port 0 and 1 disabled
        enable_mask = 3'b100;
        tick();
        check("Mask disable 0+1: winner", aw_grant_idx, 2);

        // All disabled
        enable_mask = 3'b000;
        tick();
        check("All masked: no grant", aw_grant_valid, 0);

        // Restore
        enable_mask = 3'b111;

        // ============================================================
        $display("\n========== ROUND-ROBIN BASIC ==========");
        // ============================================================
        aw_mode = 1;
        aw_req_valid = 3'b111;

        // After reset, rr_ptr=0, so scan starts at 1
        // Need to reset to get clean rr_ptr state
        aresetn = 0;
        repeat (3) tick();
        aresetn = 1;
        repeat (2) tick();

        aw_mode = 1;
        aw_req_valid = 3'b111;
        enable_mask = 3'b111;
        aging_thresh = 32'd0;
        tick();

        // rr_ptr=0 after reset, scan starts at (0+1)%3 = 1
        check("RR first grant: winner", aw_grant_idx, 1);
        check("RR first grant: valid", aw_grant_valid, 1);

        // Take the grant, rr_ptr advances to 1
        take_grant();
        tick();

        // rr_ptr=1, scan starts at (1+1)%3 = 2
        check("RR second grant: winner", aw_grant_idx, 2);

        take_grant();
        tick();

        // rr_ptr=2, scan starts at (2+1)%3 = 0
        check("RR third grant: winner", aw_grant_idx, 0);

        take_grant();
        tick();

        // rr_ptr=0, scan starts at 1 again - full cycle
        check("RR wraps: winner", aw_grant_idx, 1);

        // ============================================================
        $display("\n========== ROUND-ROBIN WITH GAPS ==========");
        // ============================================================

        // Reset rr_ptr
        aresetn = 0;
        repeat (3) tick();
        aresetn = 1;
        repeat (2) tick();

        aw_mode = 1;
        enable_mask = 3'b111;

        // Only ports 0 and 2 requesting
        aw_req_valid = 3'b101;
        tick();

        // rr_ptr=0, scan: 1 (not valid), 2 (valid) -> winner=2
        check("RR gap: skip 1, pick 2", aw_grant_idx, 2);

        take_grant();
        tick();

        // rr_ptr=2, scan: 0 (valid) -> winner=0
        check("RR gap: pick 0", aw_grant_idx, 0);

        take_grant();
        tick();

        // rr_ptr=0, scan: 1 (not valid), 2 (valid) -> winner=2
        check("RR gap: back to 2", aw_grant_idx, 2);

        // ============================================================
        $display("\n========== RR POINTER HOLDS WITHOUT TAKEN ==========");
        // ============================================================

        aresetn = 0;
        repeat (3) tick();
        aresetn = 1;
        repeat (2) tick();

        aw_mode = 1;
        aw_req_valid = 3'b111;
        enable_mask = 3'b111;
        aging_thresh = 32'd0;
        tick();

        check("RR no-take: winner is 1", aw_grant_idx, 1);

        // Don't take - wait a few cycles
        repeat (3) tick();
        check("RR no-take: still 1", aw_grant_idx, 1);

        // Now take
        take_grant();
        tick();
        check("RR after take: advances to 2", aw_grant_idx, 2);

        // ============================================================
        $display("\n========== AGING OVERRIDE ==========");
        // ============================================================

        aresetn = 0;
        repeat (3) tick();
        aresetn = 1;
        repeat (2) tick();

        aw_mode = 0;
        priority_cfg = 3'd0;
        enable_mask = 3'b111;
        aging_thresh = 32'd2;
        aw_req_valid = 3'b110;

        tick();
        check("Aging before threshold: winner", aw_grant_idx, 1);

        tick();
        check("Aging at threshold: winner", aw_grant_idx, 1);

        aw_req_valid = 3'b100;
        tick();
        check("Aging override: aged port 2 wins", aw_grant_idx, 2);
        check("Aging override: valid", aw_grant_valid, 1);
        check("Aging override: meta addr", aw_grant_meta.addr, 32'hA000_2000);

        take_grant();
        tick();
        check("Aging clears after take: valid", aw_grant_valid, 1);
        check("Aging clears after take: winner", aw_grant_idx, 2);
        
        // ============================================================
        $display("\n========== AGING DISABLED ==========");
        // ============================================================

        aresetn = 0;
        repeat (3) tick();
        aresetn = 1;
        repeat (2) tick();

        aw_mode = 0;
        priority_cfg = 3'd0;
        enable_mask = 3'b111;
        aging_thresh = 32'd0;
        aw_req_valid = 3'b010;

        repeat (4) tick();
        aw_req_valid = 3'b110;
        tick();
        check("Aging disabled: fixed priority still wins", aw_grant_idx, 1);

        // ============================================================
        $display("\n========== AGING TIMING (registered compare) ==========");
        // ============================================================
        // Port 0 has top priority and is issued every cycle; port 2 waits.
        // wait_cnt[2] reaches the threshold after THRESH cycles, the registered
        // compare (aged_q) sees it one edge later: port 2 wins after THRESH+1.
        aw_req_valid = 3'b000;
        grant_taken  = 1'b0;
        aresetn = 0;
        repeat (3) tick();
        aresetn = 1;
        tick();

        aw_mode     = 0;
        priority_cfg = 3'd0;
        enable_mask  = 3'b111;
        aging_thresh = 32'd4;
        grant_taken  = 1'b1;          // the current winner issues every cycle
        aw_req_valid = 3'b101;
        cyc = 0;
        while (aw_grant_idx != 2'd2 && cyc < 20) begin
            tick();
            cyc++;
        end
        check("Aging timing: port 2 wins after THRESH+1 = 5 cycles", cyc, 5);
        check("Aging timing: grant valid", aw_grant_valid, 1);

        // Port 2 is issued on the next edge, so its ingress request drops.
        // aged_q[2] is still 1 for that cycle; masking with eligible must stop
        // a second grant to port 2.
        tick();
        aw_req_valid = 3'b001;
        #1;
        check("Aging timing: stale aged flag masked, port 0 wins", aw_grant_idx, 0);
        check("Aging timing: grant valid", aw_grant_valid, 1);
        tick();
        check("Aging timing: port 0 keeps winning", aw_grant_idx, 0);
        grant_taken  = 1'b0;
        aging_thresh = 32'd0;

        // ============================================================
        $display("\n========== METADATA PASSTHROUGH ==========");
        // ============================================================

        aw_mode = 0;
        priority_cfg = 3'd0;
        aging_thresh = 32'd0;
        aw_req_valid = 3'b010;  // only port 1
        tick();

        check("Meta port1 src_port", aw_grant_meta.src_port, 1);
        check("Meta port1 id", aw_grant_meta.id, 1);
        check("Meta port1 addr", aw_grant_meta.addr, 32'hA000_1000);
        check("Meta port1 qos_in", aw_grant_meta.qos_in, 1);

        aw_req_valid = 3'b100;  // only port 2
        tick();

        check("Meta port2 src_port", aw_grant_meta.src_port, 2);
        check("Meta port2 addr", aw_grant_meta.addr, 32'hA000_2000);

        // ============================================================
        $display("\n==========================================");
        $display("  RESULTS: %0d/%0d passed, %0d failed", pass_count, test_count, fail_count);
        $display("==========================================\n");

        repeat (5) tick();
        $finish;
    end

endmodule
