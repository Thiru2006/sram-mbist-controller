`timescale 1ns/1ps
`default_nettype none

module sram #(
    parameter integer DEPTH = 64,
    parameter integer WIDTH = 8,
    localparam integer AW = $clog2(DEPTH)
) (
    input  wire clk,
    input  wire en,
    input  wire we,
    input  wire [AW-1:0] addr,
    input  wire [WIDTH-1:0] wdata,
    output reg  [WIDTH-1:0] rdata
);

    reg [WIDTH-1:0] mem [0:DEPTH-1];

    always @(posedge clk) begin
        if (en) begin
            if (we)
                mem[addr] <= wdata;
            else
                rdata <= mem[addr];
        end
    end

endmodule

`default_nettype wire
