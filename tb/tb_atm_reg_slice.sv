`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// tb_atm_reg_slice -- self-checking testbench for the 2-entry valid/ready
// register slice (skid buffer).
//
// Timing convention (race-free in any simulator):
//   - the testbench drives inputs 1 ns after a rising edge,
//   - monitors and checkers sample on the falling edge, when everything the
//     next rising edge will see is already stable.
//
// What is checked:
//   1. reset state (m_valid=0, s_ready=1)
//   2. no beat lost, duplicated or reordered (reference queue), under random
//      valid/ready patterns
//   3. AXI stability on the output: once m_valid is high and m_ready is low,
//      m_valid stays high and m_data does not change until the handshake
//   4. s_ready is registered: raising m_ready does not raise s_ready until the next edge
//   5. full throughput: with both sides always ready, one beat per cycle
//   6. reset in the middle of traffic empties the slice
//////////////////////////////////////////////////////////////////////////////////

module tb_atm_reg_slice;

    localparam int CLK_PERIOD = 10;
    localparam int W          = 16;
    localparam int N_RANDOM   = 2000;   // beats in the random test

    logic aclk = 0;
    logic aresetn = 0;
    always #(CLK_PERIOD/2) aclk = ~aclk;

    logic         s_valid, s_ready;
    logic [W-1:0] s_data;
    logic         m_valid, m_ready;
    logic [W-1:0] m_data;

    atm_reg_slice #(.W(W)) dut (.*);

    int test_count = 0, pass_count = 0, fail_count = 0;

    task automatic check(input string name, input logic [63:0] got, input logic [63:0] exp);
        test_count++;
        if (got === exp) begin pass_count++; $display("[PASS] %s: got 0x%0h", name, got); end
        else begin fail_count++; $display("[FAIL] %s: got 0x%0h, expected 0x%0h", name, got, exp); end
    endtask

    task automatic tick(); @(posedge aclk); #1; endtask

    // Small deterministic PRNG (xorshift32) so every simulator sees the same stimulus
    logic [31:0] rng = 32'h1234_5678;
    function automatic logic [31:0] rnd();
        rng ^= rng << 13; rng ^= rng >> 17; rng ^= rng << 5;
        return rng;
    endfunction

    //=========================================================================
    // Monitors / checkers (sample on the falling edge)
    //=========================================================================
    logic [W-1:0] ref_q[$];          // beats accepted on s, not yet seen on m
    int           n_in = 0, n_out = 0;
    int           order_err = 0, stab_err = 0;
    logic         prev_stall = 0;    // m_valid && !m_ready at the previous edge
    logic [W-1:0] prev_m_data;
    logic         chk_en = 0;        // checkers active only while traffic runs

    always @(negedge aclk) if (aresetn && chk_en) begin
        // (3) output stability: a stalled beat must still be there, unchanged
        if (prev_stall && !(m_valid && m_data === prev_m_data)) begin
            stab_err++;
            if (stab_err <= 5) $display("[FAIL] stability: m_valid=%0b m_data=0x%0h, stalled beat was 0x%0h at t=%0t",
                                        m_valid, m_data, prev_m_data, $time);
        end
        prev_stall  = m_valid && !m_ready;
        prev_m_data = m_data;

        // (2) scoreboard
        if (s_valid && s_ready) begin ref_q.push_back(s_data); n_in++; end
        if (m_valid && m_ready) begin
            if (ref_q.size() == 0) begin
                order_err++; $display("[FAIL] beat 0x%0h came out with nothing outstanding", m_data);
            end else begin
                logic [W-1:0] exp_d;
                exp_d = ref_q.pop_front();
                if (m_data !== exp_d) begin
                    order_err++;
                    if (order_err <= 5) $display("[FAIL] order: got 0x%0h, expected 0x%0h at t=%0t", m_data, exp_d, $time);
                end
            end
            n_out++;
        end
    end

    //=========================================================================
    // Driver for one random run: the source keeps s_valid/s_data stable until
    // accepted (as AXI requires); valid and ready probabilities are percentages.
    //=========================================================================
    task automatic random_run(input int n_beats, input int p_valid, input int p_ready);
        logic [W-1:0] next_d = 16'h0001;
        int  sent  = 0;
        int  guard = 0;
        logic hs;
        s_valid = 0;
        while ((sent < n_beats || ref_q.size() != 0) && guard < 50*n_beats) begin
            // 1 ns after an edge: choose this cycle's inputs
            if (!s_valid && sent < n_beats && (rnd() % 100) < p_valid) begin
                s_valid = 1; s_data = next_d;          // held until accepted
            end
            m_ready = ((rnd() % 100) < p_ready);
            @(negedge aclk);
            hs = s_valid && s_ready;                    // what the coming edge will do
            tick();
            if (hs) begin s_valid = 0; sent++; next_d++; end
            guard++;
        end
        s_valid = 0;
        m_ready = 1;
        repeat (3) tick();
    endtask

    initial begin
        s_valid = 0; s_data = '0; m_ready = 0;
        aresetn = 0;
        repeat (5) tick();
        aresetn = 1;
        tick();

        // ============================================================
        $display("\n========== RESET STATE ==========");
        // ============================================================
        check("m_valid after reset", m_valid, 0);
        check("s_ready after reset", s_ready, 1);

        // ============================================================
        $display("\n========== SINGLE BEAT, OUTPUT READY ==========");
        // ============================================================
        chk_en = 1;
        m_ready = 1;
        s_valid = 1; s_data = 16'hA5A5;
        tick();                     // accepted on this edge, lands in the output register
        s_valid = 0;
        check("1 cycle latency: m_valid", m_valid, 1);
        check("1 cycle latency: m_data", m_data, 16'hA5A5);
        tick();
        check("drained: m_valid", m_valid, 0);

        // ============================================================
        $display("\n========== STALL: SKID ENTRY FILLS, s_ready DROPS ==========");
        // ============================================================
        m_ready = 0;
        s_valid = 1; s_data = 16'h0001;
        tick();                     // beat 1 -> output register
        check("stall: beat 1 at output", m_data, 16'h0001);
        check("stall: s_ready still high (skid empty)", s_ready, 1);
        s_data = 16'h0002;
        tick();                     // beat 2 -> skid entry
        s_valid = 0;
        check("stall: s_ready low (skid full)", s_ready, 0);
        check("stall: output unchanged", m_data, 16'h0001);
        repeat (3) tick();
        check("stall: still beat 1 after 3 cycles", m_data, 16'h0001);
        check("stall: s_ready still low", s_ready, 0);
        m_ready = 1;                // downstream frees up mid-cycle ...
        #2;
        check("s_ready registered: no same-cycle path from m_ready", s_ready, 0);
        tick();
        check("drain: beat 2 from skid", m_data, 16'h0002);
        check("drain: s_ready back high", s_ready, 1);
        tick();
        check("drain: empty", m_valid, 0);

        // ============================================================
        $display("\n========== FULL THROUGHPUT ==========");
        // ============================================================
        begin
            int out_before;
            out_before = n_out;
            m_ready = 1;
            s_valid = 1;
            for (int i = 0; i < 100; i++) begin
                s_data = 16'h1000 + i[15:0];
                tick();
            end
            s_valid = 0;
            repeat (2) tick();
            check("100 beats in 100 cycles, all delivered", n_out - out_before, 100);
        end

        // ============================================================
        $display("\n========== RANDOM VALID/READY ==========");
        // ============================================================
        random_run(N_RANDOM, 70, 50);
        random_run(N_RANDOM, 30, 90);
        random_run(N_RANDOM, 95, 20);
        check("random: every beat delivered (in == out)", n_in == n_out, 1);
        check("random: nothing left in flight", ref_q.size(), 0);
        check("random: no order/data errors", order_err, 0);
        check("random: no stability violations", stab_err, 0);
        $display("  [INFO] %0d beats through the slice", n_out);

        // ============================================================
        $display("\n========== RESET WHILE FULL ==========");
        // ============================================================
        chk_en = 0;
        m_ready = 0;
        s_valid = 1; s_data = 16'hBEEF;
        repeat (2) tick();          // output + skid both full
        s_valid = 0;
        check("full before reset: s_ready low", s_ready, 0);
        aresetn = 0;
        tick();
        aresetn = 1;
        ref_q.delete();
        check("after reset: m_valid low", m_valid, 0);
        check("after reset: s_ready high", s_ready, 1);

        $display("\n==========================================");
        $display("  RESULTS: %0d/%0d passed, %0d failed", pass_count, test_count, fail_count);
        $display("==========================================\n");
        $finish;
    end

    initial begin
        #2_000_000;
        $display("[ERROR] timeout");
        $finish;
    end

endmodule
