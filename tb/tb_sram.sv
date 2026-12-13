`timescale 1ns/1ps

module tb_sram;

    reg clk = 0;
    reg en = 0;
    reg we = 0;

    reg [5:0] addr;
    reg [7:0] wdata;

    wire [7:0] rdata;

    integer i;

    sram dut (.*);

    // 100 MHz clock
    always #5 clk = ~clk;

    task automatic access_mem(
        input bit enable,
        input bit wr,
        input [5:0] a,
        input [7:0] d
    );
        @(negedge clk);

        en = enable;
        we = wr;
        addr = a;
        wdata = d;

        @(posedge clk);
        #1;
    endtask

    task automatic check_data(
        input [7:0] expected
    );
        if (rdata !== expected)
            $fatal(
                1,
                "addr=%0d expected=%h actual=%h",
                addr, expected, rdata
            );
    endtask

    initial begin

        $dumpfile("build/sram.vcd");
        $dumpvars(0, tb_sram);

        // Write a distinct pattern to every address
        for (i = 0; i < 64; i = i + 1)
            access_mem(1, 1, i, 8'hA5 ^ i);

        // Read and verify every address
        for (i = 0; i < 64; i = i + 1) begin
            access_mem(1, 0, i, 0);
            check_data(8'hA5 ^ i);
        end

        // Disabled read
        access_mem(0, 0, 0, 0);
        check_data(8'h9A);

        // Disabled write
        access_mem(0, 1, 0, 8'hFF);
        check_data(8'h9A);

        // Confirm address zero was protected
        access_mem(1, 0, 0, 0);
        check_data(8'hA5);

        // Overwrite address 32
        access_mem(1, 1, 32, 8'h3C);
        check_data(8'hA5);

        // Verify updated data
        access_mem(1, 0, 32, 0);
        check_data(8'h3C);

        $display("PASS: 64 addresses, disabled access, write hold, overwrite");

        $finish;

    end

endmodule
