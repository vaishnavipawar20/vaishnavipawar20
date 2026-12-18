// ============================================================
// uart_tx : 8N1 UART transmitter, bit time = 16 ticks of tick16
//   tx_req : a byte is waiting (TX FIFO not empty)
//   tx_ack : pulse when the byte is taken (FIFO pop)
// ============================================================
module uart_tx (
    input  wire       clk,
    input  wire       rst,
    input  wire       tick16,
    input  wire       tx_req,
    input  wire [7:0] din,
    output reg        tx_ack,
    output reg        txd,
    output reg        busy
);
    localparam [1:0] S_IDLE = 2'd0, S_START = 2'd1, S_DATA = 2'd2, S_STOP = 2'd3;
 
    reg [1:0] state = S_IDLE;
    reg [3:0] tcnt  = 4'd0;
    reg [2:0] bidx  = 3'd0;
    reg [7:0] shreg = 8'd0;
 
    always @(posedge clk) begin
        if (rst) begin
            state  <= S_IDLE;
            txd    <= 1'b1;
            busy   <= 1'b0;
            tx_ack <= 1'b0;
            tcnt   <= 4'd0;
            bidx   <= 3'd0;
            shreg  <= 8'd0;
        end else begin
            tx_ack <= 1'b0;
            case (state)
                S_IDLE: begin
                    txd  <= 1'b1;
                    busy <= 1'b0;
                    if (tick16 && tx_req) begin
                        shreg  <= din;
                        tx_ack <= 1'b1;      // pop the FIFO
                        txd    <= 1'b0;      // start bit
                        busy   <= 1'b1;
                        tcnt   <= 4'd0;
                        state  <= S_START;
                    end
                end
 
                S_START: if (tick16) begin
                    tcnt <= tcnt + 4'd1;
                    if (tcnt == 4'd15) begin
                        tcnt  <= 4'd0;
                        bidx  <= 3'd0;
                        txd   <= shreg[0];   // LSB first
                        state <= S_DATA;
                    end
                end
 
                S_DATA: if (tick16) begin
                    tcnt <= tcnt + 4'd1;
                    if (tcnt == 4'd15) begin
                        tcnt  <= 4'd0;
                        shreg <= {1'b0, shreg[7:1]};
                        if (bidx == 3'd7) begin
                            txd   <= 1'b1;   // stop bit
                            state <= S_STOP;
                        end else begin
                            bidx <= bidx + 3'd1;
                            txd  <= shreg[1];
                        end
                    end
                end
 
                S_STOP: if (tick16) begin
                    tcnt <= tcnt + 4'd1;
                    if (tcnt == 4'd15) begin
                        tcnt  <= 4'd0;
                        busy  <= 1'b0;
                        state <= S_IDLE;
                    end
                end
 
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule