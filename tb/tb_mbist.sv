`timescale 1ns/1ps

module tb_mbist;

    reg clk = 0;
    reg rst_n = 0;
    reg start = 0;

    reg [7:0] background;

    reg [2:0] mode;
    reg [2:0] fault_bit;
    reg [5:0] fault_addr;

    wire en, we, busy, done, fail;

    wire [5:0] addr, first_addr;

    wire [7:0] wdata, rdata;
    wire [7:0] first_expected, first_actual;

    wire [2:0] first_phase;

    integer bg, m, i, j, hits, cases;

    always #5 clk = ~clk;

    mbist_controller dut (.*);

    // Seed the selected word outside the March sequence.
    wire seed = start && !busy;

    mbist_sram ram (
        .clk(clk),
        .en(seed || en),
        .we(seed || we),
        .addr(seed ? fault_addr : addr),
        .wdata(seed ? background : wdata),
        .rdata(rdata),
        .mode(seed ? 3'd0 : mode),
        .fault_addr(fault_addr),
        .fault_bit(fault_bit)
    );

    task automatic run(
        input [2:0] kind,
        input [5:0] site,
        input [2:0] lane,
        input [7:0] A,
        input bit last_only
    );

        integer k, p, loc;

        reg wr, seen;

        reg [7:0] data, exp, got;
        reg [2:0] ph;

        begin

            @(negedge clk);

            if ({busy,done,en} !== 3'b000)
                $fatal(1, "Idle");

            mode = kind;
            fault_addr = site;
            fault_bit = lane;

            background = A;
            start = 1;
            seen = 0;

            for (k = 0; k < 640; k = k + 1) begin

                @(negedge clk);

                start = 0;

                // Confirm the controller captured A at start.
                background = ~A;

                // Independent command prediction
                if (k < 64) begin

                    p = 0;
                    loc = k;
                    wr = 1;
                    data = A;

                end else if (k >= 576) begin

                    p = 5;
                    loc = k - 576;
                    wr = 0;
                    data = A;

                end else begin

                    p = 1 + (k - 64) / 128;

                    loc = ((k - 64) / 2) % 64;

                    if (p >= 3)
                        loc = 63 - loc;

                    wr = k % 2;

                    data = (p[0] ^ wr) ? A : ~A;

                end

                if ({busy,done,en,we,addr} !==
                    {3'b101,wr,loc[5:0]} ||
                    (wr && wdata !== data))
                    $fatal(1, "Command %0d", k);

                // Directed final-read test
                if (last_only && k == 639)
                    ram.core.mem.mem[63] = A ^ 8'h01;

                @(posedge clk);
                #1;

                if (!wr) begin

                    if (^rdata === 1'bx)
                        $fatal(1, "Unknown data");

                    if (rdata != data) begin

                        if (loc != site)
                            $fatal(1, "Wrong address");

                        if (!seen) begin

                            seen = 1;
                            exp = data;
                            got = rdata;
                            ph = p;

                        end

                    end

                end

            end

            // Check the final response-handling cycle
            @(negedge clk);

            if ({busy,done,en} !== 3'b100)
                $fatal(1, "Drain");

            @(posedge clk);
            #1;

            if ({busy,done,en,fail} !== {3'b010,seen})
                $fatal(1, "Status");

            // Verify first-failure diagnostics
            if (seen &&
                {first_addr,first_phase,first_expected,first_actual}
                !== {site,ph,exp,got})
                $fatal(1, "First failure");

            // Verify expected detection behavior
            if (seen !==
                (last_only ||
                (kind != 0 && (kind != 5 || (A[lane] ^ A[lane + 1])))))
                $fatal(1, "Coverage");

            if (last_only && ph !== 5)
                $fatal(1, "Final read");

            if ($test$plusargs("demo"))
                $display(
                    "A=%h mode=%0d fail=%b addr=%0d phase=%0d exp=%h got=%h",
                    A, kind, fail, first_addr, first_phase,
                    first_expected, first_actual
                );

            // Verify one-cycle done pulse
            @(posedge clk);
            #1;

            if (done !== 0 || fail !== seen)
                $fatal(1, "Done pulse or fail hold");

        end

    endtask

    initial begin

        repeat(2) @(negedge clk);

        rst_n = 1;

        if ($test$plusargs("demo")) begin

            $dumpfile("build/mbist.vcd");
            $dumpvars(0, tb_mbist);

            run(0, 0, 0, 0, 0);

            run(1, 32, 1, 0, 0);

            run(5, 32, 0, 0, 0);

            run(5, 32, 0, 8'h55, 0);

        end else begin

            for (bg = 0; bg < 2; bg = bg + 1) begin

                run(0, 0, 0, bg ? 8'h55 : 0, 0);

                for (m = 1; m <= 5; m = m + 1) begin

                    hits = 0;
                    cases = 0;

                    for (i = 0; i < 64; i = i + 1)
                        for (j = 0; j < (m == 5 ? 7 : 8); j = j + 1) begin

                            run(m, i, j, bg ? 8'h55 : 0, 0);

                            if ($test$plusargs("report"))
                                $display("CASE %0d %0d %0d %0d %0d %0d %0d %0d", bg,m,i,j,fail,first_phase,first_expected,first_actual);
                            hits = hits + fail;
                            cases = cases + 1;

                        end

                    $display(
                        "bg=%0d mode=%0d detected %0d/%0d",
                        bg, m, hits, cases
                    );

                end

            end

        end

        // Inject a failure exclusively at the final read
        run(0, 63, 0, 0, 1);

        $display("PASS: command sequence, coverage, first failure and final read");

        $finish;

    end

endmodule
