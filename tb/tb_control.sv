`timescale 1ns/1ps

module tb_control;

    reg clk = 0;
    reg rst_n = 0;
    reg start = 0;
    reg fault_en = 0;

    reg [7:0] background = 0;

    // Inject SA1 at address 3, bit 2.
    wire stuck = 1'b1;
    wire [5:0] fault_addr = 6'd3;
    wire [2:0] fault_bit = 3'd2;

    wire busy, done, fail, en, we;

    wire [5:0] addr, first_addr;
    wire [2:0] first_phase;

    wire [7:0] wdata, rdata;
    wire [7:0] first_expected, first_actual;

    wire [24:0] diag = {
        first_addr,
        first_phase,
        first_expected,
        first_actual
    };

    localparam [24:0] HIT = {
        6'd3,
        3'd1,
        8'h00,
        8'h04
    };

    integer cut, k;

    always #5 clk = ~clk;

    mbist_controller dut (.*);

    faulty_sram ram (.*);


    // Sample after registered updates.
    task automatic tick;

        @(posedge clk);
        #1;

    endtask


    // Launch a healthy or faulty campaign.
    task automatic launch(input bit inject);

        rst_n = 1;

        fault_en = inject;

        background = inject ? 8'h00 : 8'h55;

        start = 1;

        tick();

        start = 0;

        if (
            {busy,done,fail,en,we,addr,wdata}
            !== {5'b10011,6'd0,background}
            || diag !== 0
        )
            $fatal(1, "Bad launch at cut=%0d", cut);

    endtask


    initial begin

        tick();

        for (cut=0; cut<=641; cut=cut+1) begin

            // Begin a faulty campaign.
            launch(1);

            for (k=0; k<cut; k=k+1) begin

                if ({busy,done,en} !== {2'b10,k<640})
                    $fatal(
                        1,
                        "Bad busy status at k=%0d",
                        k
                    );

                tick();

                // M1 reads address 3 on command 71.
                // The controller compares it on edge 72.
                if (
                    fail !== (k>=71) ||
                    diag !== (k>=71 ? HIT : 25'd0)
                )
                    $fatal(
                        1,
                        "Bad failure capture at k=%0d",
                        k
                    );

            end

            if (cut<641) begin

                // Assert reset together with start.
                // Reset must take priority.
                rst_n = 0;
                start = 1;

                #1;

                // SRAM commands must be suppressed.
                if ({en,we} !== 2'b00)
                    $fatal(
                        1,
                        "SRAM active during reset at cut=%0d",
                        cut
                    );

                tick();

                // Verify synchronous state clearing.
                if ({busy,done,fail,en,we,diag} !== 0)
                    $fatal(
                        1,
                        "Reset failed at cut=%0d",
                        cut
                    );

            end else if ({busy,done,fail} !== 3'b011)

                $fatal(
                    1,
                    "Faulty run did not finish"
                );

            // Immediately restart with healthy memory.
            launch(0);

            // Change the external background input.
            // The captured value must remain 0x55.
            background = 8'hAA;

            for (k=0; k<=640; k=k+1) begin

                // Pulse start at the selected busy cycle.
                start = (k==cut);

                #1;

                if (
                    {busy,done,fail,en}
                    !== {3'b100,k<640}
                    || diag !== 0
                )
                    $fatal(
                        1,
                        "Restart failed at cut=%0d k=%0d",
                        cut, k
                    );

                tick();

            end

            start = 0;

            // Verify healthy completion.
            if (
                {busy,done,fail,en} !== 4'b0100 ||
                diag !== 0
            )
                $fatal(
                    1,
                    "Bad completion at cut=%0d",
                    cut
                );

            // Verify final contents of all 64 words.
            for (k=0; k<64; k=k+1)

                if (ram.mem.mem[k] !== 8'h55)
                    $fatal(
                        1,
                        "Background changed at word %0d",
                        k
                    );

            tick();

            // Done must be a one-cycle pulse.
            if ({busy,done,fail,en,we,diag} !== 0)
                $fatal(
                    1,
                    "Bad idle status at cut=%0d",
                    cut
                );

        end

        $display(
            "PASS: 641 reset positions, 641 busy-start pulses, direct restart"
        );

        $finish;

    end

endmodule
