`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// tb_atm_wdata_steer -- self-checking testbench for the W-channel steering FSM.
//
// The three per-port W FIFOs are modelled in the testbench as queues: each
// port's head beat drives w_fifo_valid/data/strb/last, and a w_pop pulse on a
// clock edge removes that head, exactly like atm_ingress_port.
//
// Timing convention (race-free in any simulator): the testbench drives inputs
// and checks outputs mid-cycle, just after the falling edge; the DUT samples on
// the rising edge. FIFO pops are applied right after the rising edge on which
// w_pop was high.
//
// Behaviour checked:
//   - an AW issue locks the W channel to that port for AWLEN+1 beats
//   - beats leave in order, WLAST only on the final beat
//   - wsteer_ready is high ONLY when idle (no new AW while a burst is active;
//     this replaced an earlier last-beat optimisation that could deadlock)
//   - WREADY backpressure holds the beat (no pop), an empty FIFO stalls WVALID
//   - only the owning port is ever popped
//   - back-to-back bursts: one idle cycle between them
//   - random bursts/ports/backpressure against a reference model
//////////////////////////////////////////////////////////////////////////////////

import atm_pkg::*;

// Unpacks the testbench's flat FIFO-head vectors into the DUT's unpacked array
// ports. Driving them through a module output keeps every simulator's
// sensitivity lists honest (Verilator 5.020 misses direct testbench writes).
module tb_unpack_heads #(parameter int N = 3, parameter int W = 64) (
    input  logic [N*W-1:0]   d_flat,
    input  logic [N*W/8-1:0] s_flat,
    output logic [W-1:0]     d [N-1:0],
    output logic [W/8-1:0]   s [N-1:0]
);
    always_comb
        for (int i = 0; i < N; i++) begin
            d[i] = d_flat[i*W +: W];
            s[i] = s_flat[i*W/8 +: W/8];
        end
endmodule

module tb_atm_wdata_steer;

    localparam int CLK_PERIOD = 10;
    localparam int N_INGRESS = atm_pkg::N_INGRESS;
    localparam int DATA_W = atm_pkg::DATA_W;

    logic aclk = 0;
    logic aresetn = 0;
    always #(CLK_PERIOD/2) aclk = ~aclk;

    logic aw_issue;
    logic [1:0] aw_issue_idx;
    logic [7:0] aw_issue_len;
    logic [N_INGRESS-1:0] w_fifo_valid;
    logic [DATA_W-1:0] w_fifo_data [N_INGRESS-1:0];
    logic [DATA_W/8-1:0] w_fifo_strb [N_INGRESS-1:0];
    logic [N_INGRESS-1:0] w_fifo_last;
    logic m_axi_out_wready;
    logic [DATA_W-1:0] m_axi_out_wdata;
    logic [DATA_W/8-1:0] m_axi_out_wstrb;
    logic m_axi_out_wlast;
    logic m_axi_out_wvalid;
    logic wsteer_ready;
    logic [N_INGRESS-1:0] w_pop;

    logic [N_INGRESS*DATA_W-1:0]   head_data_flat;
    logic [N_INGRESS*DATA_W/8-1:0] head_strb_flat;
    tb_unpack_heads #(.N(N_INGRESS), .W(DATA_W)) u_unpack (
        .d_flat(head_data_flat), .s_flat(head_strb_flat), .d(w_fifo_data), .s(w_fifo_strb));

    atm_wdata_steer dut (.*);

    int test_count = 0, pass_count = 0, fail_count = 0;

    task automatic check(input string name, input logic [63:0] got, input logic [63:0] exp);
        test_count++;
        if (got === exp) begin pass_count++; $display("[PASS] %s: got 0x%0h", name, got); end
        else begin fail_count++; $display("[FAIL] %s: got 0x%0h, expected 0x%0h", name, got, exp); end
    endtask

    //=========================================================================
    // FIFO model: one queue of {last, strb, data} per port
    //=========================================================================
    typedef struct packed { logic last; logic [DATA_W/8-1:0] strb; logic [DATA_W-1:0] data; } beat_t;
    // Plain arrays with head/tail counters (portable across simulators)
    localparam int QD = 4096;
    beat_t fifo_mem [N_INGRESS][QD];
    int    head [N_INGRESS];
    int    tail [N_INGRESS];
    function automatic int qsize(input int port); return tail[port] - head[port]; endfunction

    // Builds the head-of-FIFO view and writes each array in one assignment
    // (whole-array writes wake up every simulator's sensitivity lists).
    task automatic drive_heads();
        logic [N_INGRESS-1:0] v, l;
        logic [DATA_W-1:0]    d [N_INGRESS-1:0];
        logic [DATA_W/8-1:0]  st [N_INGRESS-1:0];
        logic [N_INGRESS*DATA_W-1:0]   df;
        logic [N_INGRESS*DATA_W/8-1:0] sf;
        for (int i = 0; i < N_INGRESS; i++) begin
            beat_t h;
            h = fifo_mem[i][head[i] % QD];
            v[i]  = (qsize(i) != 0);
            d[i]  = v[i] ? h.data : '0;
            st[i] = v[i] ? h.strb : '0;
            l[i]  = v[i] ? h.last : 1'b0;
        end
        w_fifo_valid = v;
        w_fifo_last  = l;
        for (int i = 0; i < N_INGRESS; i++) begin
            df[i*DATA_W +: DATA_W]     = d[i];
            sf[i*DATA_W/8 +: DATA_W/8] = st[i];
        end
        head_data_flat = df;    // one whole-vector write per signal
        head_strb_flat = sf;
    endtask

    task automatic push(input int port, input logic [DATA_W-1:0] data, input logic last);
        beat_t b; b.data = data; b.strb = 8'hFF; b.last = last;
        fifo_mem[port][tail[port] % QD] = b;
        tail[port]++;
        drive_heads();
    endtask

    task automatic drop_head(input int port);
        head[port]++;
        drive_heads();
    endtask

    // Load a whole burst of n beats into a port's FIFO: data = base + k
    task automatic push_burst(input int port, input logic [DATA_W-1:0] base, input int n);
        for (int k = 0; k < n; k++) push(port, base + k, k == n - 1);
    endtask

    // Advance one clock. The testbench works mid-cycle (just after the falling
    // edge): inputs set there are stable long before the rising edge the DUT
    // samples, and outputs read there have fully settled.
    int pops_seen [N_INGRESS];
    task automatic tick();
        logic [N_INGRESS-1:0] pop_now;
        #1;
        pop_now = w_pop;                // what the coming rising edge will do
        @(posedge aclk); #1;
        for (int i = 0; i < N_INGRESS; i++)
            if (pop_now[i]) begin
                if (qsize(i) == 0) begin
                    fail_count++; $display("[FAIL] port %0d popped while its FIFO was empty", i);
                end else head[i]++;
                pops_seen[i]++;
            end
        drive_heads();
        @(negedge aclk); #1;
    endtask

    // One-cycle AW issue pulse (the egress mux only issues when wsteer_ready=1).
    task automatic issue_aw(input logic [1:0] idx, input logic [7:0] len);
        aw_issue = 1; aw_issue_idx = idx; aw_issue_len = len;
        tick();
        aw_issue = 0;
    endtask

    //=========================================================================
    // Monitor: every accepted W beat, sampled on the falling edge
    //=========================================================================
    beat_t out_q[$];
    always @(negedge aclk)
        if (aresetn && m_axi_out_wvalid && m_axi_out_wready) begin
            beat_t b; b.data = m_axi_out_wdata; b.strb = m_axi_out_wstrb; b.last = m_axi_out_wlast;
            out_q.push_back(b);
        end

    logic [31:0] rng = 32'hC0FF_EE11;
    function automatic logic [31:0] rnd();
        rng ^= rng << 13; rng ^= rng >> 17; rng ^= rng << 5;
        return rng;
    endfunction

    initial begin
        aw_issue = 0; aw_issue_idx = 0; aw_issue_len = 0;
        m_axi_out_wready = 0;
        for (int i = 0; i < N_INGRESS; i++) begin head[i] = 0; tail[i] = 0; pops_seen[i] = 0; end
        drive_heads();

        aresetn = 0;
        repeat (5) tick();
        aresetn = 1;
        tick();

        // ============================================================
        $display("\n========== IDLE STATE ==========");
        // ============================================================
        check("idle: wvalid", m_axi_out_wvalid, 0);
        check("idle: wsteer_ready", wsteer_ready, 1);
        check("idle: w_pop", w_pop, 3'b000);

        // ============================================================
        $display("\n========== SINGLE BEAT (len=0), port 0 ==========");
        // ============================================================
        push(0, 64'hAAAA_BBBB_CCCC_DDDD, 1'b1);
        m_axi_out_wready = 1;
        issue_aw(2'd0, 8'd0);       // owner locked on this edge
        check("single: wvalid", m_axi_out_wvalid, 1);
        check("single: wdata", m_axi_out_wdata, 64'hAAAA_BBBB_CCCC_DDDD);
        check("single: wstrb", m_axi_out_wstrb, 8'hFF);
        check("single: wlast", m_axi_out_wlast, 1);
        check("single: wsteer_ready low while active", wsteer_ready, 0);
        check("single: w_pop port 0", w_pop, 3'b001);
        tick();                     // beat accepted
        check("single: back to idle", m_axi_out_wvalid, 0);
        check("single: wsteer_ready high when idle", wsteer_ready, 1);
        check("single: FIFO 0 empty", qsize(0), 0);

        // ============================================================
        $display("\n========== 4-BEAT BURST (len=3), port 1 ==========");
        // ============================================================
        push_burst(1, 64'h1111_0000_0000_0001, 4);
        push(1, 64'h1111_0000_0000_00FF, 1'b1);   // next burst's beat: must NOT be taken
        issue_aw(2'd1, 8'd3);
        for (int k = 0; k < 4; k++) begin
            check($sformatf("4beat b%0d: wdata", k), m_axi_out_wdata, 64'h1111_0000_0000_0001 + k);
            check($sformatf("4beat b%0d: wlast", k), m_axi_out_wlast, (k == 3));
            check($sformatf("4beat b%0d: wsteer_ready low", k), wsteer_ready, 0);
            check($sformatf("4beat b%0d: pop only port 1", k), w_pop, 3'b010);
            tick();
        end
        check("4beat: idle after 4 beats", m_axi_out_wvalid, 0);
        check("4beat: wsteer_ready high", wsteer_ready, 1);
        check("4beat: exactly one beat left in FIFO 1", qsize(1), 1);
        drop_head(1);

        // ============================================================
        $display("\n========== BACKPRESSURE (wready low) ==========");
        // ============================================================
        push_burst(2, 64'hDEAD_0000_0000_0000, 2);
        m_axi_out_wready = 0;
        issue_aw(2'd2, 8'd1);
        check("BP: wvalid", m_axi_out_wvalid, 1);
        check("BP: no pop without wready", w_pop, 3'b000);
        repeat (3) tick();
        check("BP: still valid after 3 cycles", m_axi_out_wvalid, 1);
        check("BP: beat 0 held", m_axi_out_wdata, 64'hDEAD_0000_0000_0000);
        check("BP: FIFO untouched", qsize(2), 2);
        m_axi_out_wready = 1;
        #1;
        check("BP: pop as soon as wready", w_pop, 3'b100);
        tick();
        check("BP: beat 1", m_axi_out_wdata, 64'hDEAD_0000_0000_0001);
        check("BP: beat 1 is last", m_axi_out_wlast, 1);
        check("BP: wsteer_ready still low on the final beat", wsteer_ready, 0);
        tick();
        check("BP: idle", m_axi_out_wvalid, 0);
        check("BP: wsteer_ready high", wsteer_ready, 1);

        // ============================================================
        $display("\n========== EMPTY FIFO STALLS WVALID ==========");
        // ============================================================
        m_axi_out_wready = 1;
        issue_aw(2'd0, 8'd0);       // port 0 FIFO is empty
        check("stall: wvalid low", m_axi_out_wvalid, 0);
        check("stall: no pop", w_pop, 3'b000);
        check("stall: wsteer_ready low (burst owned)", wsteer_ready, 0);
        repeat (2) tick();
        check("stall: still waiting", m_axi_out_wvalid, 0);
        push(0, 64'hFEED_FACE_FEED_FACE, 1'b1);
        #1;
        check("stall: wvalid once data arrives", m_axi_out_wvalid, 1);
        check("stall: correct data", m_axi_out_wdata, 64'hFEED_FACE_FEED_FACE);
        tick();
        check("stall: idle after the beat", m_axi_out_wvalid, 0);

        // ============================================================
        $display("\n========== PORT ISOLATION ==========");
        // ============================================================
        push_burst(0, 64'h0000_0000_0000_A000, 2);
        push_burst(1, 64'h0000_0000_0000_B000, 1);
        push_burst(2, 64'h0000_0000_0000_C000, 1);
        begin
            int p1, p2;
            p1 = pops_seen[1]; p2 = pops_seen[2];
            issue_aw(2'd0, 8'd1);
            repeat (2) tick();
            check("isolation: port 0 drained", qsize(0), 0);
            check("isolation: port 1 not popped", pops_seen[1] - p1, 0);
            check("isolation: port 2 not popped", pops_seen[2] - p2, 0);
        end
        drop_head(1); drop_head(2);

        // ============================================================
        $display("\n========== BACK-TO-BACK BURSTS ==========");
        // ============================================================
        push_burst(2, 64'h2222_0000_0000_0000, 1);
        push_burst(0, 64'h0000_0000_0000_2222, 1);
        issue_aw(2'd2, 8'd0);
        check("B2B first: wdata", m_axi_out_wdata, 64'h2222_0000_0000_0000);
        check("B2B: wsteer_ready low during first", wsteer_ready, 0);
        tick();
        check("B2B: wsteer_ready high the cycle after the last beat", wsteer_ready, 1);
        issue_aw(2'd0, 8'd0);
        check("B2B second: wdata", m_axi_out_wdata, 64'h0000_0000_0000_2222);
        check("B2B second: pop port 0", w_pop, 3'b001);
        tick();
        check("B2B: idle", m_axi_out_wvalid, 0);

        // ============================================================
        $display("\n========== RANDOM BURSTS vs REFERENCE ==========");
        // ============================================================
        begin
            beat_t exp_q[$];
            int n_bursts;
            n_bursts = 200;
            out_q.delete();
            for (int b = 0; b < n_bursts; b++) begin
                int port, len;
                port = rnd() % N_INGRESS;
                len  = rnd() % 8;                   // 1..8 beats
                for (int k = 0; k <= len; k++) begin
                    beat_t x; x.data = {16'(b), 16'(port), 32'(k)}; x.strb = 8'hFF; x.last = (k == len);
                    exp_q.push_back(x);
                end
                push_burst(port, {16'(b), 16'(port), 32'd0}, len + 1);
                while (!wsteer_ready) begin
                    m_axi_out_wready = (rnd() % 100) < 60;
                    tick();
                end
                issue_aw(port[1:0], len[7:0]);
                while (!wsteer_ready) begin
                    m_axi_out_wready = (rnd() % 100) < 60;
                    tick();
                end
            end
            m_axi_out_wready = 1;
            repeat (3) tick();
            check("random: beat count", out_q.size(), exp_q.size());
            begin
                int mism;
                mism = 0;
                for (int i = 0; i < exp_q.size() && i < out_q.size(); i++)
                    if (out_q[i] !== exp_q[i]) begin
                        mism++;
                        if (mism <= 3) $display("  [INFO] beat %0d: got 0x%0h last=%0b, expected 0x%0h last=%0b",
                                                i, out_q[i].data, out_q[i].last, exp_q[i].data, exp_q[i].last);
                    end
                check("random: every beat in order with correct WLAST", mism, 0);
            end
            check("random: all FIFOs drained", qsize(0) + qsize(1) + qsize(2), 0);
            $display("  [INFO] %0d bursts, %0d beats", n_bursts, out_q.size());
        end

        $display("\n==========================================");
        $display("  RESULTS: %0d/%0d passed, %0d failed", pass_count, test_count, fail_count);
        $display("==========================================\n");
        $finish;
    end

    initial begin
        #5_000_000;
        $display("[ERROR] timeout");
        $finish;
    end

endmodule
