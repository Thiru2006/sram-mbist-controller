`timescale 1ns/1ps

module tb_params #(
    parameter integer D = 64,
    parameter integer W = 8
);

    localparam AW = $clog2(D);
    localparam BW = W > 1 ? $clog2(W) : 1;

    reg clk = 0;
    reg rst_n = 0;
    reg start = 0;

    reg fault_en, stuck;

    reg [AW-1:0] fault_addr;
    reg [BW-1:0] fault_bit;

    reg [W-1:0] background;

    wire en, we, busy, done, fail;

    wire [AW-1:0] addr, first_addr;

    wire [W-1:0] wdata, rdata;
    wire [W-1:0] first_expected, first_actual;

    wire [2:0] first_phase;

    localparam [W-1:0] CHECKERBOARD = {W{2'b01}};

    integer ticks = 0, started, elapsed;

    always #5 clk = ~clk;

    always @(posedge clk)
        ticks <= ticks + 1;

    mbist_controller #(
        .DEPTH(D),
        .WIDTH(W)
    ) dut (.*);

    faulty_sram #(
        .DEPTH(D),
        .WIDTH(W)
    ) ram (.*);


    // Verify one expected SRAM command.
    task automatic command(
        input bit wr,
        input integer loc,
        input [W-1:0] data
    );

        @(negedge clk);

        if ({busy,done,en,we} !== {3'b101,wr} ||
            addr !== loc ||
            (wr && wdata !== data))
            $fatal(
                1,
                "Bad command: expected addr=%0d wr=%b",
                loc, wr
            );

        @(posedge clk);
        #1;

        // Independently predict the read response.
        if (!wr) begin

            if (fault_en && loc == fault_addr)
                data[fault_bit] = stuck;

            if (rdata !== data)
                $fatal(
                    1,
                    "Read mismatch at %0d",
                    loc
                );

        end

    endtask


    task automatic run(
        input bit inject,
        input bit sa,
        input [W-1:0] a
    );

        integer i;

        reg [W-1:0] b, exp, got;

        begin

            @(negedge clk);

            background = a;
            b = ~a;

            fault_en = inject;
            stuck = sa;

            fault_addr = sa ? 0 : D-1;
            fault_bit = sa ? 0 : W-1;

            start = 1;

            @(posedge clk);
            #1;

            start = 0;
            started = ticks;

            if ({busy,done,fail} !== 3'b100)
                $fatal(1, "Bad start");

            // M0
            for (i=0; i<D; i=i+1)
                command(1,i,a);

            // M1
            for (i=0; i<D; i=i+1) begin
                command(0,i,a);
                command(1,i,b);
            end

            // M2
            for (i=0; i<D; i=i+1) begin
                command(0,i,b);
                command(1,i,a);
            end

            // M3
            for (i=D-1; i>=0; i=i-1) begin
                command(0,i,a);
                command(1,i,b);
            end

            // M4
            for (i=D-1; i>=0; i=i-1) begin
                command(0,i,b);
                command(1,i,a);
            end

            // M5
            for (i=0; i<D; i=i+1)
                command(0,i,a);

            // Verify the final comparison cycle.
            if ({busy,done,en} !== 3'b100)
                $fatal(1, "Bad drain");

            @(posedge clk);
            #1;

            if ({busy,done,en,fail} !== {3'b010,inject})
                $fatal(1, "Bad completion");

            // Measure elapsed clock cycles.
            elapsed = ticks - started;

            if (elapsed != 10*D + 1)
                $fatal(1, "Unexpected latency: %0d", elapsed);

            // Both injected campaigns use A = 0.
            // SA1 appears in M1 and SA0 in M2.
            exp = sa ? a : b;

            got = exp;
            got[fault_bit] = sa;

            if (inject && (
                first_addr !== fault_addr ||
                first_phase !== (sa ? 3'd1 : 3'd2) ||
                first_expected !== exp ||
                first_actual !== got
            ))
                $fatal(1, "Bad first failure");

            @(posedge clk);
            #1;

            if ({busy,done,en,fail} !== {3'b000,inject})
                $fatal(1, "Bad idle status");

        end

    endtask


    initial begin

        repeat (2) @(negedge clk);

        rst_n = 1;

        run(1,0,0);

        run(1,1,0);

        run(0,0,CHECKERBOARD);

        $display(
            "PASS %0dx%0d: 3 runs, %0d cycles/run",
            D, W, elapsed
        );

        $finish;

    end

endmodule
