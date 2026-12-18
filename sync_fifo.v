// ============================================================
// sync_fifo : single clock FIFO, first-word-fall-through (dout = head)
//   DEPTH = 64 bytes (same as SC16IS752 FIFO size)
// ============================================================
module sync_fifo #(
    parameter integer DEPTH = 64,
    parameter integer AW    = 6          // log2(DEPTH)
)(
    input  wire          clk,
    input  wire          rst,       // synchronous flush
    input  wire          wr_en,
    input  wire [7:0]    din,
    input  wire          rd_en,
    output wire [7:0]    dout,      // head of FIFO
    output wire          full,
    output wire          empty,
    output reg  [AW:0]   count
);
    reg [7:0]    mem [0:DEPTH-1];
    reg [AW-1:0] wp = 0;
    reg [AW-1:0] rp = 0;
 
    assign full  = (count == DEPTH);
    assign empty = (count == 0);
    assign dout  = mem[rp];
 
    wire do_wr = wr_en && !full;
    wire do_rd = rd_en && !empty;
 
    always @(posedge clk) begin
        if (rst) begin
            wp    <= 0;
            rp    <= 0;
            count <= 0;
        end else begin
            if (do_wr) begin
                mem[wp] <= din;
                wp      <= wp + 1'b1;
            end
            if (do_rd)
                rp <= rp + 1'b1;
 
            case ({do_wr, do_rd})
                2'b10:   count <= count + 1'b1;
                2'b01:   count <= count - 1'b1;
                default: count <= count;
            endcase
        end
    end
endmodule