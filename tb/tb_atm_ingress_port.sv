`timescale 1ns / 1ps

import atm_pkg::*;

module tb_atm_ingress_port;

    localparam int CLK_PERIOD = 10;
    localparam int ID_W   = atm_pkg::ID_W;
    localparam int ADDR_W = atm_pkg::ADDR_W;
    localparam int DATA_W = atm_pkg::DATA_W;
    localparam int W_FIFO_DEPTH = 16;
    localparam int PORT_ID = 2;

    // Clock and reset
    logic aclk = 0;
    logic aresetn = 0;
    always #(CLK_PERIOD/2) aclk = ~aclk;

    // Control inputs
    logic aw_req_taken;
    logic ar_req_taken;
    logic w_pop;

    // Outputs
    logic aw_req_valid;
    aw_req_t aw_req_meta;
    logic ar_req_valid;
    ar_req_t ar_req_meta;
    logic w_fifo_valid;
    logic [DATA_W-1:0] w_fifo_data;
    logic [DATA_W/8-1:0] w_fifo_strb;
    logic w_fifo_last;

    // AXI Write Address
    logic [ID_W-1:0] s_axi_inX_awid;
    logic [ADDR_W-1:0] s_axi_inX_awaddr;
    logic [7:0] s_axi_inX_awlen;
    logic [2:0] s_axi_inX_awsize;
    logic [1:0] s_axi_inX_awburst;
    logic [3:0] s_axi_inX_awqos;
    logic s_axi_inX_awvalid;
    logic s_axi_inX_awready;

    // AXI Write Data
    logic [DATA_W-1:0] s_axi_inX_wdata;
    logic [DATA_W/8-1:0] s_axi_inX_wstrb;
    logic s_axi_inX_wlast;
    logic s_axi_inX_wvalid;
    logic s_axi_inX_wready;

    // AXI Read Address
    logic [ID_W-1:0] s_axi_inX_arid;
    logic [ADDR_W-1:0] s_axi_inX_araddr;
    logic [7:0] s_axi_inX_arlen;
    logic [2:0] s_axi_inX_arsize;
    logic [1:0] s_axi_inX_arburst;
    logic [3:0] s_axi_inX_arqos;
    logic s_axi_inX_arvalid;
    logic s_axi_inX_arready;

    // Test tracking
    int test_count = 0;
    int pass_count = 0;
    int fail_count = 0;

    // DUT
    atm_ingress_port #(
        .PORT_ID(PORT_ID),
        .W_FIFO_DEPTH(W_FIFO_DEPTH)
    ) dut (.*);
    //=========================================================================
    // Race-free timing convention: every drive and every check happens 1 ns
    // after a rising edge, so results do not depend on simulator event order.
    //=========================================================================
    task automatic tick(); @(posedge aclk); #1; endtask



    //=========================================================================
    // Check helper
    //=========================================================================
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
    // Drive AR request
    //=========================================================================
    task automatic drive_ar(
        input logic [ID_W-1:0] id,
        input logic [ADDR_W-1:0] addr,
        input logic [7:0] len,
        input logic [2:0] size,
        input logic [1:0] burst,
        input logic [3:0] qos
    );
        tick();
        s_axi_inX_arid    = id;
        s_axi_inX_araddr  = addr;
        s_axi_inX_arlen   = len;
        s_axi_inX_arsize  = size;
        s_axi_inX_arburst = burst;
        s_axi_inX_arqos   = qos;
        s_axi_inX_arvalid = 1'b1;
        while (!s_axi_inX_arready) tick();   // ready sampled before the edge
        tick();                          // handshake happens on this edge
        s_axi_inX_arvalid = 1'b0;
    endtask

    //=========================================================================
    // Drive AW request
    //=========================================================================
    task automatic drive_aw(
        input logic [ID_W-1:0] id,
        input logic [ADDR_W-1:0] addr,
        input logic [7:0] len,
        input logic [2:0] size,
        input logic [1:0] burst,
        input logic [3:0] qos
    );
        tick();
        s_axi_inX_awid    = id;
        s_axi_inX_awaddr  = addr;
        s_axi_inX_awlen   = len;
        s_axi_inX_awsize  = size;
        s_axi_inX_awburst = burst;
        s_axi_inX_awqos   = qos;
        s_axi_inX_awvalid = 1'b1;
        while (!s_axi_inX_awready) tick();   // ready sampled before the edge
        tick();                          // handshake happens on this edge
        s_axi_inX_awvalid = 1'b0;
    endtask

    //=========================================================================
    // Push one W beat
    //=========================================================================
    task automatic push_w(
        input logic [DATA_W-1:0] data,
        input logic [DATA_W/8-1:0] strb,
        input logic last
    );
        tick();
        s_axi_inX_wdata  = data;
        s_axi_inX_wstrb  = strb;
        s_axi_inX_wlast  = last;
        s_axi_inX_wvalid = 1'b1;
        while (!s_axi_inX_wready) tick();   // ready sampled before the edge
        tick();                          // handshake happens on this edge
        s_axi_inX_wvalid = 1'b0;
    endtask

    //=========================================================================
    // Pop one W beat
    //=========================================================================
    task automatic pop_w();
        tick();
        w_pop = 1'b1;
        tick();
        w_pop = 1'b0;
    endtask

    //=========================================================================
    // Stimulus
    //=========================================================================
    initial begin
        // Init
        s_axi_inX_awid = '0; s_axi_inX_awaddr = '0; s_axi_inX_awlen = '0;
        s_axi_inX_awsize = '0; s_axi_inX_awburst = '0; s_axi_inX_awqos = '0;
        s_axi_inX_awvalid = 0;
        s_axi_inX_wdata = '0; s_axi_inX_wstrb = '0; s_axi_inX_wlast = 0;
        s_axi_inX_wvalid = 0;
        s_axi_inX_arid = '0; s_axi_inX_araddr = '0; s_axi_inX_arlen = '0;
        s_axi_inX_arsize = '0; s_axi_inX_arburst = '0; s_axi_inX_arqos = '0;
        s_axi_inX_arvalid = 0;
        aw_req_taken = 0; ar_req_taken = 0; w_pop = 0;

        // Reset
        aresetn = 0;
        repeat (5) tick();
        aresetn = 1;
        repeat (2) tick();

        // ============================================================
        $display("\n========== RESET CHECKS ==========");
        // ============================================================
        check("ar_req_valid after reset", ar_req_valid, 0);
        check("aw_req_valid after reset", aw_req_valid, 0);
        check("w_fifo_valid after reset", w_fifo_valid, 0);
        check("arready after reset", s_axi_inX_arready, 1);
        check("awready after reset", s_axi_inX_awready, 1);
        check("wready after reset", s_axi_inX_wready, 1);

        // ============================================================
        $display("\n========== AR CAPTURE TESTS ==========");
        // ============================================================

        // Drive an AR request
        drive_ar(.id(6'h0A), .addr(32'hDEAD_0000), .len(8'h03),
                 .size(3'b011), .burst(2'b01), .qos(4'h5));
        tick();

        check("ar_req_valid after capture", ar_req_valid, 1);
        check("ar_meta.src_port", ar_req_meta.src_port, PORT_ID);
        check("ar_meta.id", ar_req_meta.id, 6'h0A);
        check("ar_meta.addr", ar_req_meta.addr, 32'hDEAD_0000);
        check("ar_meta.len", ar_req_meta.len, 8'h03);
        check("ar_meta.size", ar_req_meta.size, 3'b011);
        check("ar_meta.burst", ar_req_meta.burst, 2'b01);
        check("ar_meta.qos_in", ar_req_meta.qos_in, 4'h5);
        check("arready blocked while held", s_axi_inX_arready, 0);

        // Release via ar_req_taken
        tick();
        ar_req_taken = 1'b1;
        tick();
        ar_req_taken = 1'b0;
        tick();

        check("ar_req_valid after taken", ar_req_valid, 0);
        check("arready restored after taken", s_axi_inX_arready, 1);

        // ============================================================
        $display("\n========== AW CAPTURE TESTS ==========");
        // ============================================================

        drive_aw(.id(6'h1B), .addr(32'hBEEF_1000), .len(8'h07),
                 .size(3'b011), .burst(2'b01), .qos(4'hC));
        tick();

        check("aw_req_valid after capture", aw_req_valid, 1);
        check("aw_meta.src_port", aw_req_meta.src_port, PORT_ID);
        check("aw_meta.id", aw_req_meta.id, 6'h1B);
        check("aw_meta.addr", aw_req_meta.addr, 32'hBEEF_1000);
        check("aw_meta.len", aw_req_meta.len, 8'h07);
        check("awready blocked while held", s_axi_inX_awready, 0);

        // Release
        tick();
        aw_req_taken = 1'b1;
        tick();
        aw_req_taken = 1'b0;
        tick();

        check("aw_req_valid after taken", aw_req_valid, 0);
        check("awready restored after taken", s_axi_inX_awready, 1);

        // ============================================================
        $display("\n========== W FIFO BASIC TESTS ==========");
        // ============================================================

        // Push 4 beats
        push_w(.data(64'hAAAA_AAAA_1111_1111), .strb(8'hFF), .last(0));
        push_w(.data(64'hBBBB_BBBB_2222_2222), .strb(8'hFF), .last(0));
        push_w(.data(64'hCCCC_CCCC_3333_3333), .strb(8'hFF), .last(0));
        push_w(.data(64'hDDDD_DDDD_4444_4444), .strb(8'hFF), .last(1));
        tick();

        check("w_fifo_valid after 4 pushes", w_fifo_valid, 1);
        check("w_fifo_data head = beat 0", w_fifo_data, 64'hAAAA_AAAA_1111_1111);
        check("w_fifo_last head = 0", w_fifo_last, 0);

        // Pop beat 0, check beat 1
        pop_w();
        tick();
        check("w_fifo_data after pop = beat 1", w_fifo_data, 64'hBBBB_BBBB_2222_2222);

        // Pop beat 1, check beat 2
        pop_w();
        tick();
        check("w_fifo_data after pop = beat 2", w_fifo_data, 64'hCCCC_CCCC_3333_3333);

        // Pop beat 2, check beat 3 (last)
        pop_w();
        tick();
        check("w_fifo_data after pop = beat 3", w_fifo_data, 64'hDDDD_DDDD_4444_4444);
        check("w_fifo_last = 1 on last beat", w_fifo_last, 1);

        // Pop beat 3, FIFO should be empty
        pop_w();
        tick();
        check("w_fifo_valid empty after all pops", w_fifo_valid, 0);
        check("wready still high when empty", s_axi_inX_wready, 1);

        // ============================================================
        $display("\n========== W FIFO SIMULTANEOUS PUSH+POP ==========");
        // ============================================================

        // Push one beat first so FIFO is non-empty
        push_w(.data(64'h1111_0000_1111_0000), .strb(8'hFF), .last(0));
        tick();
        check("w_fifo_valid before simul test", w_fifo_valid, 1);

        // Now push and pop on the same cycle
        tick();
        s_axi_inX_wdata  = 64'h2222_0000_2222_0000;
        s_axi_inX_wstrb  = 8'hFF;
        s_axi_inX_wlast  = 1'b1;
        s_axi_inX_wvalid = 1'b1;
        w_pop             = 1'b1;
        tick();
        s_axi_inX_wvalid = 1'b0;
        w_pop             = 1'b0;
        tick();

        // After simultaneous push+pop: old head popped, new data pushed
        // FIFO should still have 1 entry (the newly pushed one)
        check("w_fifo_valid after simul push+pop", w_fifo_valid, 1);
        check("w_fifo_data is new push", w_fifo_data, 64'h2222_0000_2222_0000);
        check("w_fifo_last is new push last", w_fifo_last, 1);

        // Pop to empty
        pop_w();
        tick();
        check("w_fifo_valid empty after final pop", w_fifo_valid, 0);

        // ============================================================
        $display("\n========== W FIFO FULL TEST ==========");
        // ============================================================

        // Fill the FIFO to capacity
        for (int i = 0; i < W_FIFO_DEPTH; i++) begin
            push_w(.data(64'(i)), .strb(8'hFF), .last(i == W_FIFO_DEPTH - 1));
        end
        tick();

        check("wready low when full", s_axi_inX_wready, 0);
        check("w_fifo_valid when full", w_fifo_valid, 1);
        check("w_fifo_data head = 0", w_fifo_data, 64'd0);

        // Pop one, wready should restore
        pop_w();
        tick();
        check("wready restored after pop from full", s_axi_inX_wready, 1);
        check("w_fifo_data head = 1 after pop", w_fifo_data, 64'd1);

        // Drain the rest
        for (int i = 0; i < W_FIFO_DEPTH - 1; i++) begin
            pop_w();
        end
        tick();
        check("w_fifo_valid empty after full drain", w_fifo_valid, 0);

        // ============================================================
        $display("\n==========================================");
        $display("  RESULTS: %0d/%0d passed, %0d failed", pass_count, test_count, fail_count);
        $display("==========================================\n");

        repeat (5) tick();
        $finish;
    end

endmodule