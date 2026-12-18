// ============================================================
// spi_master : byte-wise SPI master, mode 0 (CPOL=0, CPHA=0), MSB first
//   start : begin one byte. CS goes low at the first byte and stays low
//           while hold = 1, so a command byte + data byte can share one
//           CS-low period (required by the SC16IS752).
//   hold  : 1 = keep CS asserted after this byte; 0 = release CS
//   done  : 1 clk pulse when the byte is finished, rx_data is valid
//   SCK   : 50 MHz / (2 * HALF_DIV) = 1 MHz with HALF_DIV = 25
// ============================================================
module spi_master #(
    parameter integer HALF_DIV = 25
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       start,
    input  wire       hold,
    input  wire [7:0] tx_data,
    output reg        busy,
    output reg        done,
    output reg  [7:0] rx_data,
    output reg        sck,
    output reg        mosi,
    input  wire       miso,
    output reg        cs_n
);
    localparam [2:0] S_IDLE = 3'd0, S_SETUP = 3'd1, S_HIGH = 3'd2,
                     S_LOW  = 3'd3, S_TAIL  = 3'd4;
 
    reg [2:0] st     = S_IDLE;
    reg [7:0] cnt    = 8'd0;
    reg [2:0] bitn   = 3'd0;
    reg [7:0] txsh   = 8'd0;
    reg [7:0] rxsh   = 8'd0;
    reg       hold_r = 1'b0;
 
    always @(posedge clk) begin
        done <= 1'b0;
        if (rst) begin
            st      <= S_IDLE;
            busy    <= 1'b0;
            sck     <= 1'b0;
            mosi    <= 1'b1;
            cs_n    <= 1'b1;
            cnt     <= 8'd0;
            bitn    <= 3'd0;
            txsh    <= 8'd0;
            rxsh    <= 8'd0;
            rx_data <= 8'd0;
            hold_r  <= 1'b0;
        end else begin
            case (st)
                S_IDLE: begin
                    sck <= 1'b0;
                    if (start) begin
                        busy   <= 1'b1;
                        cs_n   <= 1'b0;
                        txsh   <= tx_data;
                        mosi   <= tx_data[7];
                        hold_r <= hold;
                        bitn   <= 3'd0;
                        cnt    <= 8'd0;
                        st     <= S_SETUP;
                    end
                end
 
                // SCK low phase -> rising edge (sample MISO)
                S_SETUP, S_LOW: begin
                    if (cnt == HALF_DIV - 1) begin
                        cnt   <= 8'd0;
                        sck   <= 1'b1;
                        rxsh  <= {rxsh[6:0], miso};
                        st    <= S_HIGH;
                    end else begin
                        cnt <= cnt + 8'd1;
                    end
                end
 
                // SCK high phase -> falling edge (change MOSI)
                S_HIGH: begin
                    if (cnt == HALF_DIV - 1) begin
                        cnt <= 8'd0;
                        sck <= 1'b0;
                        if (bitn == 3'd7) begin
                            st <= S_TAIL;
                        end else begin
                            bitn <= bitn + 3'd1;
                            txsh <= {txsh[6:0], 1'b0};
                            mosi <= txsh[6];
                            st   <= S_LOW;
                        end
                    end else begin
                        cnt <= cnt + 8'd1;
                    end
                end
 
                // last half period, then release CS (if hold = 0)
                S_TAIL: begin
                    if (cnt == HALF_DIV - 1) begin
                        cnt     <= 8'd0;
                        if (!hold_r) cs_n <= 1'b1;
                        rx_data <= rxsh;
                        busy    <= 1'b0;
                        done    <= 1'b1;
                        st      <= S_IDLE;
                    end else begin
                        cnt <= cnt + 8'd1;
                    end
                end
 
                default: st <= S_IDLE;
            endcase
        end
    end
endmodule