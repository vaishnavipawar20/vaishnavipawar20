// ============================================================
// sc16is752_channel : one UART channel of the SC16IS752 model
//   - 64-byte TX FIFO and 64-byte RX FIFO
//   - register set: RHR/THR, IER, IIR/FCR, LCR, MCR, LSR, MSR, SPR,
//                   TXLVL, RXLVL, DLL, DLH  (DLAB = LCR[7])
//   - 8N1 framing, 16x oversampling, MCR[4] = internal loopback
// Register access (we / re / addr / wdata) comes from the SPI slave.
// ============================================================
module sc16is752_channel #(
    parameter integer DEF_DIV = 27          // 50 MHz / (16 x 115200)
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       we,                   // register write strobe
    input  wire       re,                   // register read strobe (pop / clear)
    input  wire [3:0] addr,                 // register address A[3:0]
    input  wire [7:0] wdata,
    output reg  [7:0] rdata,                // combinational read data
    output wire       irq,                  // active-high interrupt
    output wire       txd,
    input  wire       rxd
);
    // ---------------- registers ----------------
    reg [3:0] ier     = 4'h0;
    reg       fifo_en = 1'b0;
    reg [7:0] lcr     = 8'h03;              // 8N1, DLAB = 0
    reg [7:0] mcr     = 8'h00;
    reg [7:0] spr     = 8'h00;
    reg [7:0] dll     = DEF_DIV & 255;
    reg [7:0] dlh     = (DEF_DIV >> 8) & 255;
    reg       rx_flush = 1'b0;
    reg       tx_flush = 1'b0;
    reg       oe_flag  = 1'b0;              // LSR[1] overrun  (cleared by LSR read)
    reg       fe_flag  = 1'b0;              // LSR[3] framing  (cleared by LSR read)
 
    // ---------------- wires ----------------
    wire        dlab = lcr[7];
    wire [15:0] divisor = {dlh, dll};
    wire        tick16;
    wire        tx_ack, tx_busy, txd_int, rxd_int;
    wire [7:0]  txf_dout, rxf_dout, rx_byte;
    wire        txf_full, txf_empty, rxf_full, rxf_empty;
    wire [6:0]  txf_count, rxf_count;
    wire        rx_valid, rx_fe;
    wire        thr_we, rxf_pop;
    wire        rls_int, rda_int, thr_int;
    wire [3:0]  iir_code;
    wire [7:0]  iir, lsr;
 
    assign thr_we  = we && !dlab && (addr == 4'h0);      // write THR
    assign rxf_pop = re && !dlab && (addr == 4'h0);      // read  RHR
 
    // ---------------- baud generator ----------------
    uart_baud_gen u_baud (
        .clk(clk), .rst(rst), .divisor(divisor), .prescale4(mcr[7]), .tick16(tick16)
    );
 
    // ---------------- TX path ----------------
    sync_fifo #(.DEPTH(64), .AW(6)) u_txf (
        .clk(clk), .rst(rst | tx_flush),
        .wr_en(thr_we), .din(wdata), .rd_en(tx_ack),
        .dout(txf_dout), .full(txf_full), .empty(txf_empty), .count(txf_count)
    );
 
    uart_tx u_tx (
        .clk(clk), .rst(rst), .tick16(tick16),
        .tx_req(~txf_empty), .din(txf_dout),
        .tx_ack(tx_ack), .txd(txd_int), .busy(tx_busy)
    );
 
    assign txd     = mcr[4] ? 1'b1 : txd_int;     // loopback: pin idles high
    assign rxd_int = mcr[4] ? txd_int : rxd;      // loopback: TX -> RX
 
    // ---------------- RX path ----------------
    uart_rx u_rx (
        .clk(clk), .rst(rst), .tick16(tick16), .rxd(rxd_int),
        .data_valid(rx_valid), .data_out(rx_byte), .frame_err(rx_fe)
    );
 
    sync_fifo #(.DEPTH(64), .AW(6)) u_rxf (
        .clk(clk), .rst(rst | rx_flush),
        .wr_en(rx_valid), .din(rx_byte), .rd_en(rxf_pop),
        .dout(rxf_dout), .full(rxf_full), .empty(rxf_empty), .count(rxf_count)
    );
 
    // ---------------- status / interrupts ----------------
    assign lsr = {fe_flag,                       // [7] FIFO data error (simplified)
                  (txf_empty & ~tx_busy),        // [6] TEMT
                  txf_empty,                     // [5] THRE
                  1'b0,                          // [4] BI (not generated)
                  fe_flag,                       // [3] FE
                  1'b0,                          // [2] PE (parity not implemented)
                  oe_flag,                       // [1] OE
                  ~rxf_empty};                   // [0] DR
 
    assign rls_int = ier[2] & (oe_flag | fe_flag);
    assign rda_int = ier[0] & ~rxf_empty;
    assign thr_int = ier[1] & txf_empty;
    assign irq     = rls_int | rda_int | thr_int;
 
    assign iir_code = rls_int ? 4'b0110 :        // receiver line status
                      rda_int ? 4'b0100 :        // RX data available
                      thr_int ? 4'b0010 :        // THR empty
                                4'b0001;         // no interrupt
    assign iir = {fifo_en, fifo_en, 2'b00, iir_code};
 
    // ---------------- register read mux ----------------
    always @(*) begin
        case (addr)
            4'h0: rdata = dlab ? dll : (rxf_empty ? 8'h00 : rxf_dout);
            4'h1: rdata = dlab ? dlh : {4'h0, ier};
            4'h2: rdata = iir;
            4'h3: rdata = lcr;
            4'h4: rdata = mcr;
            4'h5: rdata = lsr;
            4'h6: rdata = 8'h00;                 // MSR: no modem lines in this design
            4'h7: rdata = spr;
            4'h8: rdata = {1'b0, 7'd64 - txf_count};   // TXLVL = free spaces
            4'h9: rdata = {1'b0, rxf_count};           // RXLVL = characters stored
            default: rdata = 8'h00;
        endcase
    end
 
    // ---------------- register write + flags ----------------
    always @(posedge clk) begin
        if (rst) begin
            ier      <= 4'h0;
            fifo_en  <= 1'b0;
            lcr      <= 8'h03;
            mcr      <= 8'h00;
            spr      <= 8'h00;
            dll      <= DEF_DIV & 255;
            dlh      <= (DEF_DIV >> 8) & 255;
            rx_flush <= 1'b0;
            tx_flush <= 1'b0;
            oe_flag  <= 1'b0;
            fe_flag  <= 1'b0;
        end else begin
            rx_flush <= 1'b0;
            tx_flush <= 1'b0;
 
            if (we) begin
                if (dlab && addr == 4'h0)       dll <= wdata;
                else if (dlab && addr == 4'h1)  dlh <= wdata;
                else begin
                    case (addr)
                        4'h1: ier <= wdata[3:0];
                        4'h2: begin                        // FCR
                            fifo_en  <= wdata[0];
                            rx_flush <= wdata[1];
                            tx_flush <= wdata[2];
                        end
                        4'h3: lcr <= wdata;
                        4'h4: mcr <= wdata;
                        4'h7: spr <= wdata;
                        default: ;
                    endcase
                end
            end
 
            // LSR read clears the error flags
            if (re && !dlab && addr == 4'h5) begin
                oe_flag <= 1'b0;
                fe_flag <= 1'b0;
            end
            // new errors (set after the clear above so they win)
            if (rx_valid) begin
                if (rxf_full) oe_flag <= 1'b1;
                if (rx_fe)    fe_flag <= 1'b1;
            end
        end
    end
endmodule