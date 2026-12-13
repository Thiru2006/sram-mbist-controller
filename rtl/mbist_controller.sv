`timescale 1ns/1ps
`default_nettype none

module mbist_controller #(
    parameter integer DEPTH = 64,
    parameter integer WIDTH = 8,
    localparam integer AW = $clog2(DEPTH)
) (
    input wire clk,
    input wire rst_n,
    input wire start,
    input wire [WIDTH-1:0] background,

    output reg busy,
    output reg done,
    output reg fail,

    output reg [AW-1:0] first_addr,
    output reg [WIDTH-1:0] first_expected,
    output reg [WIDTH-1:0] first_actual,
    output reg [2:0] first_phase,

    output wire en,
    output wire we,
    output reg [AW-1:0] addr,
    output wire [WIDTH-1:0] wdata,

    input wire [WIDTH-1:0] rdata
);

    localparam [AW-1:0] LAST = DEPTH - 1;

    localparam [2:0] INIT   = 0,
                     UP_A   = 1,
                     UP_B   = 2,
                     DOWN_A = 3,
                     DOWN_B = 4,
                     VERIFY = 5,
                     DRAIN  = 6;

    reg [2:0] phase;
    reg [2:0] read_phase;

    reg write_half;
    reg pending;

    reg [AW-1:0] read_addr;

    reg [WIDTH-1:0] a;
    reg [WIDTH-1:0] expected;

    wire descending =
        phase == DOWN_A || phase == DOWN_B;

    wire boundary =
        descending ? addr == 0 : addr == LAST;

    wire read_b =
        phase == UP_B || phase == DOWN_B;

    // SRAM command generation
    assign en = rst_n && busy && phase != DRAIN;

    assign we = en && (phase == INIT || write_half);

    assign wdata =
        (phase == UP_A || phase == DOWN_A) ? ~a : a;

    always @(posedge clk) begin

        done <= 0;

        // Synchronous reset or new campaign
        if (!rst_n || (!busy && start)) begin

            busy <= rst_n && start;

            phase <= INIT;

            write_half <= 0;
            addr <= 0;

            a <= background;

            pending <= 0;
            fail <= 0;

            first_addr <= 0;
            first_expected <= 0;
            first_actual <= 0;
            first_phase <= 0;

        end else if (busy) begin

            // Compare the previous read response
            if (pending && rdata != expected && !fail) begin

                fail <= 1;

                first_addr <= read_addr;
                first_expected <= expected;
                first_actual <= rdata;
                first_phase <= read_phase;

            end

            // Register read information
            pending <= en && !we;

            if (en && !we) begin

                read_addr <= addr;
                expected <= read_b ? ~a : a;
                read_phase <= phase;

            end

            // Complete the final comparison
            if (phase == DRAIN) begin

                busy <= 0;
                done <= 1;

            end else if (
                phase != INIT &&
                phase != VERIFY &&
                !write_half
            ) begin

                // Hold the address for the paired write
                write_half <= 1;

            end else begin

                write_half <= 0;

                if (boundary) begin

                    phase <= phase + 1'b1;

                    // Starting address of the next sweep
                    addr <= (
                        phase == UP_B ||
                        phase == DOWN_A
                    ) ? LAST : 0;

                end else begin

                    addr <= descending
                        ? addr - 1'b1
                        : addr + 1'b1;

                end

            end

        end

    end

endmodule

`default_nettype wire
