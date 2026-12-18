// ============================================================
// reset_sync : power-on reset + synchronized reset release
//   - sh[] initial value = 0 -> rst is high right after configuration
//   - async assert from the PIN_88 button, synchronous release
// ============================================================
module reset_sync (
    input  wire clk,
    input  wire async_rst_n,   // push button, active low
    output wire rst            // active-high synchronous reset
);
    reg [3:0] sh = 4'b0000;
 
    always @(posedge clk or negedge async_rst_n) begin
        if (!async_rst_n)
            sh <= 4'b0000;
        else
            sh <= {sh[2:0], 1'b1};
    end
 
    assign rst = ~sh[3];
endmodule