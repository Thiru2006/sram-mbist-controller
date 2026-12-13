`timescale 1ns/1ps

module tb_modes;

    reg clk = 0;
    reg en = 0;
    reg we = 0;

    reg [5:0] addr;
    reg [5:0] fault_addr;

    reg [2:0] mode;
    reg [2:0] fault_bit;

    reg [7:0] wdata;

    wire [7:0] rdata;

    integer m, a, b, count;

    always #5 clk = ~clk;

    mbist_sram dut (.*);

    // Write a word, read it back and verify the result.
    task automatic check_word(
        input [5:0] loc,
        input [7:0] data,
        input [7:0] want
    );

        @(negedge clk);

        en = 1;
        we = 1;
        addr = loc;
        wdata = data;

        @(negedge clk);

        we = 0;

        @(posedge clk);
        #1;

        if (rdata !== want)
            $fatal(
                1,
                "mode=%0d addr=%0d bit=%0d wrote=%h want=%h got=%h",
                mode, loc, fault_bit, data, want, rdata
            );

        if ($test$plusargs("demo") && loc == fault_addr)
            $display(
                "mode=%0d wrote=%h read=%h",
                mode, data, rdata
            );

    endtask

    // Verify one fault configuration.
    task automatic trial(
        input [2:0] kind,
        input [5:0] site,
        input [2:0] lane
    );

        reg [7:0] mask;
        reg [7:0] pair;

        begin

            fault_addr = site;
            fault_bit = lane;

            mask = 8'h01 << lane;
            pair = 8'h03 << lane;

            mode = 0;

            // Establish known initial states.
            if (kind == 3)
                check_word(site, 8'hFF, 8'hFF);

            if (kind == 4)
                check_word(site, 0, 0);

            mode = kind;

            case (kind)

                // Stuck-at-0
                1: check_word(site, 8'hFF, ~mask);

                // Stuck-at-1
                2: check_word(site, 0, mask);

                // Rising transition fault
                3: begin

                    check_word(site, 8'hFF, 8'hFF);

                    check_word(site, 0, 0);

                    // Verify another address.
                    check_word(site ^ 1, 8'hFF, 8'hFF);

                    check_word(site, 8'hFF, ~mask);

                end

                // Falling transition fault
                4: begin

                    check_word(site, 0, 0);

                    check_word(site, 8'hFF, 8'hFF);

                    // Verify another address.
                    check_word(site ^ 1, 0, 0);

                    check_word(site, 0, mask);

                end

                // Wired-AND bridge
                5: begin

                    check_word(site, 0, 0);

                    check_word(site, 8'hFF, 8'hFF);

                    check_word(site, 8'h55, 8'h55 & ~pair);

                    check_word(site, 8'hAA, 8'hAA & ~pair);

                    check_word(site ^ 1, 8'h55, 8'h55);

                end

            endcase

        end

    endtask

    initial begin

        if ($test$plusargs("demo")) begin

            $dumpfile("build/modes.vcd");
            $dumpvars(0, tb_modes);

            trial(3, 32, 1);
            trial(4, 32, 1);
            trial(5, 32, 0);

        end else begin

            for (m = 1; m <= 5; m = m + 1) begin

                count = 0;

                for (a = 0; a < 64; a = a + 1)
                    for (b = 0; b < (m == 5 ? 7 : 8); b = b + 1) begin

                        trial(m, a, b);

                        count = count + 1;

                    end

                $display(
                    "PASS mode %0d: %0d cases",
                    m, count
                );

            end

        end

        $finish;

    end

endmodule
