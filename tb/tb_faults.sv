`timescale 1ns/1ps

module tb_faults;

    reg clk = 0;
    reg en = 0;
    reg we = 0;

    reg fault_en;
    reg stuck;

    reg [5:0] addr;
    reg [5:0] fault_addr;
    reg [2:0] fault_bit;

    reg [7:0] wdata;
    wire [7:0] rdata;

    integer a, b, s;
    integer total = 0;

    always #5 clk = ~clk;

    faulty_sram dut (.*);

    // Perform one synchronous memory operation
    task automatic access_mem(
        input bit wr,
        input [5:0] loc,
        input [7:0] data
    );

        @(negedge clk);

        en = 1;
        we = wr;
        addr = loc;
        wdata = data;

        @(posedge clk);
        #1;

    endtask

    // Verify one selected stuck-at fault
    task automatic trial(
        input [5:0] site,
        input [2:0] lane,
        input bit sa
    );

        integer i;
        reg [7:0] pattern;
        reg [7:0] expected;

        begin

            fault_addr = site;
            fault_bit = lane;
            stuck = sa;

            // Choose a pattern that activates the fault
            pattern = sa ? 8'h00 : 8'hFF;

            // Test 1: Fault injection disabled
            fault_en = 0;

            access_mem(1, site, pattern);
            access_mem(0, site, 0);

            if (rdata !== pattern)
                $fatal(1, "Bypass failed");

            // Test 2: Matching value hides the fault
            fault_en = 1;

            access_mem(1, site, ~pattern);
            access_mem(0, site, 0);

            if (rdata !== ~pattern)
                $fatal(1, "Matching value failed");

            // Test 3: Activate the fault
            for (i = 0; i < 64; i = i + 1)
                access_mem(1, i, pattern);

            // Test 4: Verify all addresses
            for (i = 0; i < 64; i = i + 1) begin

                access_mem(0, i, 0);

                expected = (i == site)
                    ? pattern ^ (8'h01 << lane)
                    : pattern;

                if (rdata !== expected)
                    $fatal(
                        1,
                        "site=%0d bit=%0d SA%0d addr=%0d expected=%h got=%h",
                        site, lane, sa, i, expected, rdata
                    );

                if (i == site && $test$plusargs("demo"))
                    $display(
                        "SA%0d written=%h read=%h XOR=%h",
                        sa, pattern, rdata, pattern ^ rdata
                    );

            end

            total = total + 1;

        end

    endtask

    initial begin

        if ($test$plusargs("demo")) begin

            $dumpfile("build/faults.vcd");
            $dumpvars(0, tb_faults);

            trial(32, 1, 0);
            trial(32, 1, 1);

        end else begin

            for (a = 0; a < 64; a = a + 1)
                for (b = 0; b < 8; b = b + 1)
                    for (s = 0; s < 2; s = s + 1)
                        trial(a, b, s);

        end

        $display("PASS: %0d stuck-at cases", total);

        $finish;

    end

endmodule
