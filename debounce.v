// ============================================================
// debounce : active-low push button -> one clock wide pulse on press
// CNT_MAX = 999999 gives ~20 ms at 50 MHz
// ============================================================
module debounce #(
    parameter integer CNT_MAX = 999999
)(
    input  wire clk,
    input  wire rst,
    input  wire btn_n,        // raw button (active low)
    output reg  btn_pulse     // 1 clk pulse when button is pressed
);
    reg       s1 = 1'b1;
    reg       s2 = 1'b1;
    reg       stable = 1'b1;
    reg [19:0] cnt = 20'd0;
 
    always @(posedge clk) begin
        s1        <= btn_n;
        s2        <= s1;
        btn_pulse <= 1'b0;
 
        if (rst) begin
            cnt    <= 20'd0;
            stable <= 1'b1;
        end else if (s2 == stable) begin
            cnt <= 20'd0;
        end else begin
            if (cnt == CNT_MAX) begin
                cnt    <= 20'd0;
                stable <= s2;
                if (s2 == 1'b0)          // falling = press
                    btn_pulse <= 1'b1;
            end else begin
                cnt <= cnt + 20'd1;
            end
        end
    end
endmodule