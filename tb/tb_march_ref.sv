`timescale 1ns/1ps

module tb_march_ref;

    reg clk = 0;
    reg en = 0;
    reg we = 0;

    reg [5:0] addr;
    reg [5:0] fault_addr;

    reg [2:0] mode;
    reg [2:0] fault_bit;

    reg [7:0] wdata;
    reg [7:0] A;
    reg [7:0] B;

    wire [7:0] rdata;

    integer reads, writes;
    integer bg, m, a, b;
    integer hits, cases;

    reg detected;

    always #5 clk = ~clk;

    mbist_sram dut (.*);

    // Perform one synchronous write.
    task automatic wr(
        input [5:0] loc,
        input [7:0] data
    );

        @(negedge clk);

        en = 1;
        we = 1;
        addr = loc;
        wdata = data;

        @(posedge clk);
        #1;

        writes = writes + 1;

    endtask

    // Perform one read and compare the response.
    task automatic rd(
        input [5:0] loc,
        input [7:0] want
    );

        @(negedge clk);

        en = 1;
        we = 0;
        addr = loc;

        @(posedge clk);
        #1;

        reads = reads + 1;

        if (^rdata === 1'bx)
            $fatal(1, "Unknown read at %0d", loc);

        if (rdata != want) begin

            if (loc != fault_addr || mode == 0)
                $fatal(
                    1,
                    "Unexpected mismatch at %0d",
                    loc
                );

            detected = 1;

        end

    endtask

    // One complete March C- campaign.
    task automatic march(
        input [2:0] kind,
        input [5:0] site,
        input [2:0] lane
    );

        integer i;

        begin

            fault_addr = site;
            fault_bit = lane;

            // Establish known initial state at the fault site.
            // This setup write is outside the March sequence.
            mode = 0;
            wr(site, A);

            mode = kind;

            detected = 0;
            reads = 0;
            writes = 0;

            // M0: ascending write A
            for (i = 0; i < 64; i = i + 1)
                wr(i, A);

            // M1: ascending read A, write B
            for (i = 0; i < 64; i = i + 1) begin
                rd(i, A);
                wr(i, B);
            end

            // M2: ascending read B, write A
            for (i = 0; i < 64; i = i + 1) begin
                rd(i, B);
                wr(i, A);
            end

            // M3: descending read A, write B
            for (i = 63; i >= 0; i = i - 1) begin
                rd(i, A);
                wr(i, B);
            end

            // M4: descending read B, write A
            for (i = 63; i >= 0; i = i - 1) begin
                rd(i, B);
                wr(i, A);
            end

            // M5: ascending read A
            for (i = 0; i < 64; i = i + 1)
                rd(i, A);

            // Verify algorithmic operation count.
            if (reads != 320 || writes != 320)
                $fatal(1, "Bad operation count");

            // Verify expected behavior for our fault models.
            if (detected !==
                (kind != 0 && (kind != 5 || (A[lane] ^ A[lane + 1]))))
                $fatal(
                    1,
                    "Unexpected result mode=%0d site=%0d bit=%0d",
                    kind, site, lane
                );

        end

    endtask

    initial begin

        // Compare conventional and checkerboard backgrounds.
        for (bg = 0; bg < 2; bg = bg + 1) begin

            A = bg ? 8'h55 : 8'h00;
            B = ~A;

            // Healthy memory reference.
            march(0, 0, 0);

            $display("A=%h B=%h healthy PASS", A, B);

            // Exhaustive single-fault campaigns.
            for (m = 1; m <= 5; m = m + 1) begin

                hits = 0;
                cases = 0;

                for (a = 0; a < 64; a = a + 1)
                    for (b = 0; b < (m == 5 ? 7 : 8); b = b + 1) begin

                        march(m, a, b);

                        if ($test$plusargs("report"))
                            $display("CASE %0d %0d %0d %0d %0d", bg,m,a,b,detected);
                        hits = hits + detected;
                        cases = cases + 1;

                    end

                $display(
                    "mode %0d detected %0d/%0d",
                    m, hits, cases
                );

            end

        end

        $display("PASS: March C- reference, 320 reads + 320 writes per run");

        $finish;

    end

endmodule
