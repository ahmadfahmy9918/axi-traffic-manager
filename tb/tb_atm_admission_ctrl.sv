`timescale 1ns / 1ps

import atm_pkg::*;

module tb_atm_admission_ctrl;
    
    localparam int N_INGRESS = atm_pkg::N_INGRESS;
    localparam int CNT_W = atm_pkg::CNT_W;
    localparam real CLK_PERIOD = 10.0;
    
    //DUT signals
    logic aclk, aresetn;
    
    logic aw_grant_valid, aw_issue;
    logic [1:0] aw_grant_idx;
    
    logic ar_grant_valid, ar_issue;
    logic [1:0] ar_grant_idx;
    
    logic [N_INGRESS-1:0] wr_done;
    logic [N_INGRESS-1:0] rd_done;
    
    logic [CNT_W-1:0] wr_cap [N_INGRESS-1:0];
    logic [CNT_W-1:0] rd_cap [N_INGRESS-1:0];
    
    logic ar_admit_ok, aw_admit_ok;
    logic [CNT_W-1:0] rd_outstanding [N_INGRESS-1:0];
    logic [CNT_W-1:0] wr_outstanding [N_INGRESS-1:0];
    
    /*
    atm_admission_ctrl #(
        .N_INGRESS(N_INGRESS),
        .CNT_W(CNT_W)
    ) dut (
        .aclk(aclk),
        .aresetn(aresetn),
        .aw_grant_valid(),
        .aw_issue(aw_issue),
        .aw_grant_idx(aw_grant_idx),
        .aw_grant_valid(aw_grant_valid),
        .aw_issue(aw_issue),
        .aw_grant_idx(aw_grant_idx),
        .wr_done(wr_done),
        .rd_done(rd_done),
        .wr_cap(wr_cap),
        .rd_cap(rd_cap),
        .ar_admit_ok(ar_admit_ok),
        .aw_admit_ok(aw_admit_ok),
        .rd_outstanding(rd_outstanding),
        .wr_outstanding(wr_outstanding)
    );*/
    
    atm_admission_ctrl dut (.*);
        
    //CLK setup
    initial aclk = 0;
    always #(CLK_PERIOD / 2) aclk = ~aclk;
    
    // Test tracking
    int pass_cnt = 0;
    int fail_cnt = 0;
    
    //==================================================
    // Helper tasks and macros
    //==================================================
    
    // Deassert all single-cycle strobes
    task automatic idle_inputs();
        aw_grant_valid = 0; aw_issue = 0; aw_grant_idx = 0;
        ar_grant_valid = 0; ar_issue = 0; ar_grant_idx = 0;
        wr_done = 0;
        rd_done = 0;
    endtask
    
    // Advance one clock and then sample outputs
    task automatic clk_step();
        @(posedge aclk);
        #1; //small settle after clock edge
    endtask
    
    //Assertion helper
    task automatic check(
        input string label, 
        input logic got, 
        input logic expected
    );
        if(got === expected) begin
            $display("[PASS] %s (got=%0b expected=%0b)", label, got, expected);
            pass_cnt++;
        end else begin
            $display("[FAIL] %s (got=%0b expected=%0b)", label, got, expected);
            fail_cnt++;
        end
    endtask    
        
    task automatic check_val(
        input string label,
        input logic [CNT_W-1:0] got, 
        input logic [CNT_W-1:0] expected
    );
        if(got === expected) begin
            $display("[PASS] %s (got=%0b expected=%0b)", label, got, expected);
            pass_cnt++;
        end else begin
            $display("[FAIL] %s (got=%0b expected=%0b)", label, got, expected);
            fail_cnt++;
        end
    endtask    
    
    //==================================================
    // Main Test Sequence
    //==================================================
    initial begin : TEST
        $display("\n======== atm_admission_ctrl testbench ========");
        
        // Initialize all caps to a mid-range value
        for(int i=0; i < N_INGRESS; i++) begin
            wr_cap[i] = 4'd4;
            rd_cap[i] = 4'd4;
        end
        idle_inputs();
        aresetn = 0;
        
        //==================================================
        // Test 1: Reset clears all counter
        //==================================================
        $display("\n--- TEST 1: Reset ---");
        repeat(3) clk_step();
        aresetn = 1;
        clk_step();
        
        for(int i=0; i < N_INGRESS; i++) begin
            check_val($sformatf("rd_outstanding[%0d]", i), rd_outstanding[i], 0);
            check_val($sformatf("wr_outstanding[%0d]", i), wr_outstanding[i], 0);
        end
        
        //==================================================
        // Test 2: Single read issue increments counter for correct port
        //==================================================
        $display("\n--- TEST 2: Single AR issue (port 1) ---");
        idle_inputs();
        ar_grant_valid = 1;
        ar_issue = 1;
        ar_grant_idx = 2'd1;
        clk_step();
        idle_inputs();
        clk_step();
        
        check_val("rd_outstanding[1] == 1", rd_outstanding[1], 1);
        check_val("rd_outstanding[0] == 0", rd_outstanding[0], 0);
        check_val("rd_outstanding[2] == 0", rd_outstanding[2], 0);
        
        //==================================================
        // Test 3: Single write issue increments counter for correct port
        //==================================================
        $display("\n--- TEST 3: Single AW issue (port 3) ---");
        idle_inputs();
        aw_grant_valid = 1;
        aw_issue = 1;
        aw_grant_idx = 2'd2;
        clk_step();
        idle_inputs();
        clk_step();
        
        check_val("wr_outstanding[2] == 1", wr_outstanding[2], 1);
        check_val("wr_outstanding[0] == 0", wr_outstanding[0], 0);
        check_val("wr_outstanding[1] == 0", wr_outstanding[1], 0);
        
        //==================================================
        // Test 4: rd_done decrements outstanding 
        //==================================================
        $display("\n--- TEST 4: rd_done (port 1) decrements ---");
        idle_inputs();
        rd_done[1] = 1;
        clk_step();
        idle_inputs();
        clk_step();
        
        check_val("rd_outstanding[1] back to 0", rd_outstanding[1], 0);
        
        //==================================================
        // Test 5: wr_done decrements outstanding 
        //==================================================
        $display("\n--- TEST 5: wr_done (port 2) decrements ---");
        idle_inputs();
        wr_done[2] = 1;
        clk_step();
        idle_inputs();
        clk_step();
        
        check_val("wr_outstanding[2] back to 0", wr_outstanding[2], 0);
        
        //==================================================
        // Test 6: simultaneous issue + done keeps counter stable
        //==================================================
        $display("\n--- TEST 6: simultaenous issue + done (port 0, RD) ---");
        //first bring counter to 2
        idle_inputs();
        for(int j=0; j<2; j++) begin
            ar_issue = 1;
            ar_grant_idx = 2'd0;
            clk_step();
            idle_inputs();
        end
        
        check_val("rd_outstanding[0] == 2 before simultaneous", rd_outstanding[0], 2);
        
        //now issue AND done at the same time - should hold at 2
        ar_issue = 1;
        ar_grant_idx = 2'd0;
        rd_done[0] = 1;
        clk_step();
        idle_inputs();
        clk_step();
        
        check_val("rd_outstanding[0] still 2 after sim issue+done", rd_outstanding[0], 2);

        //drain back to 0
        rd_done[0] = 1; clk_step(); idle_inputs();
        rd_done[0] = 1; clk_step(); idle_inputs();
        clk_step();
        
        check_val("rd_outstanding[0] drained to 0", rd_outstanding[0], 0);

        //==================================================
        // Test 7: aw_admit_ok de-asserts when cap is reached
        //==================================================
        $display("\n--- TEST 7: aw_admit_ok blocked at cap (port 2, cap=2) ---");
        wr_cap[2] = 4'd2;
        idle_inputs();
        
        // issue twice to fill to cap
        repeat(2) begin
            aw_issue = 1;
            aw_grant_idx = 2'd2;
            clk_step();
            idle_inputs();
        end
        clk_step();
        
        check_val("wr_outstanding[2] == 2", wr_outstanding[2], 2);
        
        //point selector at port 3 and check admit_ok
        aw_grant_idx = 2'd2;
        #1;
        check("aw_admit_ok LOW when outstanding==cap", aw_admit_ok, 1'b0);
        
        //==================================================
        // Test 8: aw_admit_ok re-asserts after a done
        //==================================================
        $display("\n--- TEST 8: aw_admit_ok re-asserts after a done (port 2) ---");
        wr_done[2] = 1;
        clk_step();
        idle_inputs();
        clk_step();
        
        aw_grant_idx = 2'd2;
        #1;
        check("aw_admit_ok HIGH after wr_done", aw_admit_ok, 1'b1);
        check_val("wr_outstanding[2] == 1", wr_outstanding[2], 1);
        
        //drain remaining 
        wr_done[2] = 1;
        clk_step();
        idle_inputs();
        clk_step();
        check_val("wr_outstanding[2] drained to 0", wr_outstanding[2], 0);
        wr_cap[2] = 4'd4; //restore wr_cap for port 2
        
        //==================================================
        // Test 9: ar_admit_ok de-assers when cap reached (port2, cap=3)
        //==================================================
        $display("\n--- TEST 9: ar_admit_ok blocked at cap (port 2, cap=3) ---");
        rd_cap[2] = 4'd3;
        idle_inputs();
        
        repeat(3) begin
            ar_issue = 1;
            ar_grant_idx = 2'd2;
            clk_step();
            idle_inputs();
        end
        clk_step();
        
        ar_grant_idx = 2'd2;
        #1;
        check("ar_admit_ok LOW at cap", ar_admit_ok, 1'b0);
        check_val("rd_outstanding[2] == 3", rd_outstanding[2], 3);
        
        //==================================================
        // Test 10: ar_admit_ok recovers (port 2, others not affected)
        //==================================================
        $display("\n--- TEST 10: ar_admit_ok recovery and port independence ---");
        rd_done[2] = 1;
        clk_step();
        idle_inputs();
        clk_step();
        
        ar_grant_idx = 2'd2;
        #1;
        check("ar_admit_ok HIGH after drain", ar_admit_ok, 1'b1);
        
        //ports 0 and 1 should have been untouched throughout
        check_val("rd_outstanding[0] still 0", rd_outstanding[0], 0);
        check_val("rd_outstanding[1] still 0", rd_outstanding[1], 0);
        
        //drain port 2 fully
        repeat(2) begin
            rd_done[2] = 1;
            clk_step();
            idle_inputs();
        end
        clk_step();
        check_val("rd_outstanding[2] fully drained", rd_outstanding[2], 0);
        rd_cap[2] = 4'd4; //restore read cap for port 2
        
        //==================================================
        // Test 11: Multiple ports active simultaneously (RD and WR)
        //==================================================
        $display("\n--- TEST 11: Simultaneous multi-port activity ---");
        idle_inputs();
        
        //issue RD on port 0 and WR on port 1 in the same cycle
        ar_issue = 1; ar_grant_idx = 2'd0;
        aw_issue = 1; aw_grant_idx = 2'd1;
        clk_step();
        idle_inputs();
        clk_step();
        
        check_val("rd_outstanding[0] == 1", rd_outstanding[0], 1);
        check_val("wr_outstanding[1] == 1", wr_outstanding[1], 1);
        check_val("rd_outstanding[1] == 0", rd_outstanding[1], 0); //should be unaffected
        check_val("wr_outstanding[0] == 0", wr_outstanding[0], 0); //should be unaffected
        
        //clean up
        rd_done[0] = 1; wr_done[1] = 1;
        clk_step();
        idle_inputs();
        clk_step();
        check_val("rd_outstanding[0] back to 0", rd_outstanding[0], 0);
        check_val("wr_outstanding[1] back to 0", wr_outstanding[1], 0);
        
        //==================================================
        // Test 12: Mid-run reset clears all counter
        //==================================================
        $display("\n--- TEST 12: Mid-run reset ---");
        // build up some counts
        for(int i=0; i < N_INGRESS; i++) begin
            ar_issue = 1; 
            ar_grant_idx = i[1:0];
            aw_issue = 1; 
            aw_grant_idx = i[1:0];
            clk_step();
            idle_inputs();
        end
        
        //assert reset
        aresetn = 0;
        clk_step();
        aresetn = 1;
        clk_step();
        
        for(int i=0; i < N_INGRESS; i++) begin
            check_val($sformatf("rd_outstanding[%0d] cleared by reset", i),
                      rd_outstanding[i], 0);
            check_val($sformatf("wr_outstanding[%0d] cleared by reset", i),
                      wr_outstanding[i], 0);
        end
        
        //==================================================
        // Test 13: admit_ok uses the currently-selected index (combo)
        //==================================================
        $display("\n--- TEST 13: admit_ok MUX selects correct port ---");
        idle_inputs();
        
        //fill port 0 WR to cap=4
        repeat(4) begin 
            aw_issue = 1;
            aw_grant_idx = 2'd0;
            clk_step();
            idle_inputs();
        end
        clk_step();
        
        //port 0 blocked
        aw_grant_idx = 2'd0; 
        #1;
        check("aw_admit_ok[0] LOW (full)", aw_admit_ok, 1'b0);
        
        //port 1 still free
        aw_grant_idx = 2'd1; 
        #1;
        check("aw_admit_ok[1] HIGH (empty)", aw_admit_ok, 1'b1);
        
        //drain port 0 
        repeat(4) begin
            wr_done[0] = 1;
            clk_step();
            idle_inputs();
        end
        clk_step();
        aw_grant_idx = 2'd0; 
        #1;
        check("aw_admit_ok[0] HIGH (empty) after drain", aw_admit_ok, 1'b1);
        
        //==================================================
        // Test Summary
        //==================================================
        $display("\n========================================");
        $display(" RESULTS: %0d passed, %0d failed", pass_cnt, fail_cnt);
        $display("========================================");
        
        if(fail_cnt == 0)
            $display("ALL TESTS PASSED");
        else
            $display("SOME TESTS FAILED - review output above");
            
        $finish;
    end
    
    //==================================================
    // Timout watchdog
    //==================================================
    initial begin
        #50000;
        $display("[ERROR] Stimulation timeout!");
        $finish;
    end  
endmodule
