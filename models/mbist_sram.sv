`timescale 1ns/1ps

// Simulation-only SRAM fault model.
// Configure the fault site before initializing memory.

module mbist_sram #(
    parameter integer DEPTH = 64,
    parameter integer WIDTH = 8,
    localparam integer AW = $clog2(DEPTH),
    localparam integer BW = WIDTH > 1 ? $clog2(WIDTH) : 1
) (
    input wire clk,
    input wire en,
    input wire we,

    input wire [AW-1:0] addr,
    input wire [WIDTH-1:0] wdata,

    input wire [2:0] mode,
    input wire [AW-1:0] fault_addr,
    input wire [BW-1:0] fault_bit,

    output wire [WIDTH-1:0] rdata
);

    localparam NORMAL  = 0,
               SA0     = 1,
               SA1     = 2,
               NO_RISE = 3,
               NO_FALL = 4,
               BRIDGE  = 5;

    wire hit = en && we && addr == fault_addr;

    // Obtain the actual stored word before the write.
    // Hierarchical access is for simulation only.
    wire [WIDTH-1:0] prior = core.mem.mem[addr];

    reg [WIDTH-1:0] data_in;

    always @* begin

        data_in = wdata;

        if (hit) begin

            case (mode)

                NO_RISE:
                    data_in[fault_bit] =
                        prior[fault_bit] & wdata[fault_bit];

                NO_FALL:
                    data_in[fault_bit] =
                        prior[fault_bit] | wdata[fault_bit];

                BRIDGE:
                    data_in[fault_bit +: 2] =
                        {2{&wdata[fault_bit +: 2]}};

                default:
                    data_in = wdata;

            endcase

        end

    end

    // Reject invalid configurations.
    always @(posedge clk) if (en) begin

        if (mode > BRIDGE || addr >= DEPTH)
            $fatal(1, "Invalid mode or address");

        if (mode != NORMAL &&
            (fault_addr >= DEPTH ||
             fault_bit >= WIDTH ||
             (mode == BRIDGE && fault_bit >= WIDTH-1)))
            $fatal(1, "Invalid fault site");

    end

    // Reuse the verified stuck-at SRAM model.
    faulty_sram #(
        .DEPTH(DEPTH),
        .WIDTH(WIDTH)
    ) core (
        .clk(clk),
        .en(en),
        .we(we),
        .addr(addr),
        .wdata(data_in),
        .rdata(rdata),
        .fault_en(mode == SA0 || mode == SA1),
        .stuck(mode == SA1),
        .fault_addr(fault_addr),
        .fault_bit(fault_bit)
    );

endmodule
