// ============================================================
// uart_rx : 8N1 UART receiver, oversampled 16x
//   - start bit detected on falling edge, sampled at mid-bit
//   - data bits sampled at mid-bit (every 16 ticks)
//   - frame_err pulses if the stop bit is 0
// ============================================================
module uart_rx (
    input  wire       clk,
    input  wire       rst,
    input  wire       tick16,
    input  wire       rxd,
    output reg        data_valid,   // 1 clk pulse: data_out is valid
    output reg  [7:0] data_out,
    output reg        frame_err     // 1 clk pulse with data_valid
);
    localparam [1:0] S_IDLE = 2'd0, S_START = 2'd1, S_DATA = 2'd2, S_STOP = 2'd3;
 
    // input synchronizer (no reset needed)
    reg rxd_s1 = 1'b1;
    reg rxd_s2 = 1'b1;
    always @(posedge clk) begin
        rxd_s1 <= rxd;
        rxd_s2 <= rxd_s1;
    end
 
    reg [1:0] state = S_IDLE;
    reg [3:0] tcnt  = 4'd0;
    reg [2:0] bidx  = 3'd0;
    reg [7:0] shreg = 8'd0;
 
    always @(posedge clk) begin
        if (rst) begin
            state      <= S_IDLE;
            tcnt       <= 4'd0;
            bidx       <= 3'd0;
            shreg      <= 8'd0;
            data_valid <= 1'b0;
            data_out   <= 8'd0;
            frame_err  <= 1'b0;
        end else begin
            data_valid <= 1'b0;
            frame_err  <= 1'b0;
            case (state)
                S_IDLE: if (tick16 && !rxd_s2) begin     // start edge
                    state <= S_START;
                    tcnt  <= 4'd0;
                end
 
                S_START: if (tick16) begin
                    if (tcnt == 4'd7) begin              // middle of start bit
                        if (!rxd_s2) begin
                            state <= S_DATA;
                            tcnt  <= 4'd0;
                            bidx  <= 3'd0;
                        end else begin
                            state <= S_IDLE;             // glitch, ignore
                        end
                    end else begin
                        tcnt <= tcnt + 4'd1;
                    end
                end
 
                S_DATA: if (tick16) begin
                    if (tcnt == 4'd15) begin             // middle of data bit
                        tcnt  <= 4'd0;
                        shreg <= {rxd_s2, shreg[7:1]};   // LSB first
                        if (bidx == 3'd7)
                            state <= S_STOP;
                        else
                            bidx <= bidx + 3'd1;
                    end else begin
                        tcnt <= tcnt + 4'd1;
                    end
                end
 
                S_STOP: if (tick16) begin
                    if (tcnt == 4'd15) begin             // middle of stop bit
                        state      <= S_IDLE;
                        data_out   <= shreg;
                        data_valid <= 1'b1;
                        frame_err  <= ~rxd_s2;
                    end else begin
                        tcnt <= tcnt + 4'd1;
                    end
                end
 
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule