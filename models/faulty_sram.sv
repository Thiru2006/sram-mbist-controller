`timescale 1ns/1ps
`default_nettype none

// Configure before initialization and hold the fault
// for the entire test campaign.

module faulty_sram #(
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

    input wire fault_en,
    input wire stuck,
    input wire [AW-1:0] fault_addr,
    input wire [BW-1:0] fault_bit,

    output wire [WIDTH-1:0] rdata
);

    reg [WIDTH-1:0] stored_data;

    // Fault injection logic
    always @* begin

        stored_data = wdata;

        if (fault_en && en && we && addr == fault_addr)
            stored_data[fault_bit] = stuck;

    end

    // Original verified SRAM
    sram #(
        .DEPTH(DEPTH),
        .WIDTH(WIDTH)
    ) mem (
        .clk(clk),
        .en(en),
        .we(we),
        .addr(addr),
        .wdata(stored_data),
        .rdata(rdata)
    );

endmodule

`default_nettype wire
