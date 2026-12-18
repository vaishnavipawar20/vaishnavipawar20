// ============================================================
// direct_uart_top : PC <-> FPGA serial link, NO SPI and NO SC16IS752
//   PIN_23 (uart_rx_pin) <- CH340 TXD  (PC -> FPGA)
//   PIN_10 (uart_tx_pin) -> CH340 RXD  (FPGA -> PC)
//   - Prints a banner after reset and on every KEY0 press
//   - Echoes every received character; CR is echoed as CR+LF
//   - 115200 8N1 from 50 MHz: divisor 27 -> 115741 baud (0.47 % error)
// ============================================================
`timescale 1ns/1ps
module direct_uart_top #(
    parameter integer DEBOUNCE_CNT = 999999     // ~20 ms @ 50 MHz
)(
    input  wire       clk50,        // PIN_24  50 MHz oscillator
    input  wire       rst_n,        // PIN_88  RESET button (active low)
    input  wire       key0_n,       // PIN_73  KEY0 (active low): resend banner
    input  wire       uart_rx_pin,  // PIN_23  FPGA RX  <- CH340 TXD
    output wire       uart_tx_pin,  // PIN_10  FPGA TX  -> CH340 RXD
    output wire [4:0] led_n         // active-low LEDs
);
    // ---------------- reset / button ----------------
    wire rst;
    reset_sync u_rst (.clk(clk50), .async_rst_n(rst_n), .rst(rst));
 
    wire banner_req;
    debounce #(.CNT_MAX(DEBOUNCE_CNT)) u_key0 (
        .clk(clk50), .rst(rst), .btn_n(key0_n), .btn_pulse(banner_req)
    );
 
    // ---------------- baud tick (16x) ----------------
    wire tick16;
    uart_baud_gen u_baud (
        .clk(clk50), .rst(rst), .divisor(16'd27), .prescale4(1'b0), .tick16(tick16)
    );
 
    // ---------------- UART RX ----------------
    wire       rx_valid, rx_fe;
    wire [7:0] rx_byte;
    uart_rx u_rx (
        .clk(clk50), .rst(rst), .tick16(tick16), .rxd(uart_rx_pin),
        .data_valid(rx_valid), .data_out(rx_byte), .frame_err(rx_fe)
    );
 
    // ---------------- TX FIFO (64 bytes) ----------------
    wire       fifo_full, fifo_empty, tx_ack;
    wire [7:0] fifo_dout;
    wire [6:0] fifo_count;
    reg       wvalid;
    reg [7:0] wdat;
 
    sync_fifo #(.DEPTH(64), .AW(6)) u_txf (
        .clk(clk50), .rst(rst),
        .wr_en(wvalid), .din(wdat),
        .rd_en(tx_ack), .dout(fifo_dout),
        .full(fifo_full), .empty(fifo_empty), .count(fifo_count)
    );
 
    // ---------------- UART TX ----------------
    wire tx_busy;
    uart_tx u_tx (
        .clk(clk50), .rst(rst), .tick16(tick16),
        .tx_req(~fifo_empty), .din(fifo_dout),
        .tx_ack(tx_ack), .txd(uart_tx_pin), .busy(tx_busy)
    );
 
    // ---------------- banner text ----------------
    // index 0,1 = CR LF ; 2..28 = text ; 29,30 = CR LF ; 31+ = end (0x00)
    function [7:0] banner_char;
        input [5:0] i;
        reg [8*27-1:0] s;
        integer k;
        begin
            s = "FPGA UART ready. Type text.";
            banner_char = 8'h00;
            if (i == 6'd0)       banner_char = 8'h0D;
            else if (i == 6'd1)  banner_char = 8'h0A;
            else if (i < 6'd29) begin
                k = i - 2;                       // 0..26
                banner_char = s[(26-k)*8 +: 8];  // first char is MSB
            end
            else if (i == 6'd29) banner_char = 8'h0D;
            else if (i == 6'd30) banner_char = 8'h0A;
        end
    endfunction
 
    // ---------------- TX writer ----------------
    // Priority each clock (while the FIFO has room):
    //   1. LF that follows an echoed CR
    //   2. pending echo byte from RX
    //   3. banner text
    reg       ep_v    = 1'b0;   // echo pending valid
    reg [7:0] ep_d    = 8'h00;  // echo pending data
    reg       lf_pend = 1'b0;   // send LF after echoed CR
    reg       ban_on  = 1'b0;   // banner in progress
    reg [5:0] bidx    = 6'd0;   // banner index
 
    always @(*) begin
        wvalid = 1'b0;
        wdat   = 8'h00;
        if (!fifo_full) begin
            if (lf_pend) begin
                wvalid = 1'b1; wdat = 8'h0A;
            end else if (ep_v) begin
                wvalid = 1'b1; wdat = ep_d;
            end else if (ban_on && banner_char(bidx) != 8'h00) begin
                wvalid = 1'b1; wdat = banner_char(bidx);
            end
        end
    end
 
    always @(posedge clk50) begin
        if (rst) begin
            ep_v    <= 1'b0;
            lf_pend <= 1'b0;
            ban_on  <= 1'b1;        // banner after power-up / reset
            bidx    <= 6'd0;
        end else begin
            // consume the byte that was written this cycle
            if (wvalid) begin
                if (lf_pend) begin
                    lf_pend <= 1'b0;
                end else if (ep_v) begin
                    ep_v <= 1'b0;
                    if (ep_d == 8'h0D) lf_pend <= 1'b1;   // echo CR -> CR+LF
                end else begin
                    bidx <= bidx + 6'd1;                  // banner char sent
                end
            end
 
            // banner finished
            if (ban_on && banner_char(bidx) == 8'h00 && !fifo_full)
                ban_on <= 1'b0;
 
            // KEY0: restart banner (overrides bidx update above)
            if (banner_req) begin
                ban_on <= 1'b1;
                bidx   <= 6'd0;
            end
 
            // new received byte -> echo pending (after consume, so it wins)
            if (rx_valid) begin
                ep_v <= 1'b1;
                ep_d <= rx_byte;
            end
        end
    end
 
    // ---------------- LEDs (active low) ----------------
    reg [25:0] hb        = 26'd0;
    reg [22:0] rx_stretch = 23'd0;
    reg [22:0] tx_stretch = 23'd0;
    always @(posedge clk50) begin
        hb <= hb + 26'd1;
        if (rx_valid)                 rx_stretch <= {23{1'b1}};
        else if (rx_stretch != 0)     rx_stretch <= rx_stretch - 23'd1;
        if (wvalid)                   tx_stretch <= {23{1'b1}};
        else if (tx_stretch != 0)     tx_stretch <= tx_stretch - 23'd1;
    end
    // led[0] heartbeat, led[1] RX activity, led[2] TX activity
    wire [4:0] led = {2'b00, (tx_stretch != 0), (rx_stretch != 0), hb[25]};
    assign led_n = ~led;
endmodule