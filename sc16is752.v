// ============================================================
// sc16is752 : RTL model of the NXP/NXP SC16IS752 dual UART
//   - SPI interface (SC16IS752 SPI command format)
//   - channel A and channel B, each with 64-byte TX/RX FIFOs
//   - XTAL1 = clk (50 MHz works: chip spec allows up to 80 MHz at 3.3 V)
//   - I2C interface and GPIO/modem pins are NOT implemented
// ============================================================
module sc16is752 #(
    parameter integer CLK_HZ = 50000000
)(
    input  wire clk,          // XTAL1 equivalent
    input  wire rst,          // active-high reset (RESET pin equivalent)
 
    // SPI slave interface
    input  wire spi_sck,
    input  wire spi_mosi,
    output wire spi_miso,
    input  wire spi_cs_n,
 
    // Channel A UART
    output wire txa,
    input  wire rxa,
    output wire irqa,
 
    // Channel B UART
    output wire txb,
    input  wire rxb,
    output wire irqb
);
    localparam integer DIV = CLK_HZ / (16 * 115200);   // = 27 @ 50 MHz
 
    wire       cmd_rw;
    wire [3:0] cmd_addr;
    wire [1:0] cmd_ch;
    wire       wr_s, rd_s;
    wire [7:0] wdata, rd_a, rd_b, next_rdata;
    wire       we_a, re_a, we_b, re_b;
 
    assign next_rdata = (cmd_ch == 2'd1) ? rd_b : rd_a;
 
    assign we_a = wr_s & (cmd_ch == 2'd0);
    assign re_a = rd_s & (cmd_ch == 2'd0);
    assign we_b = wr_s & (cmd_ch == 2'd1);
    assign re_b = rd_s & (cmd_ch == 2'd1);
 
    sc16is752_spi_slave u_spi (
        .clk(clk), .rst(rst),
        .sck(spi_sck), .mosi(spi_mosi), .cs_n(spi_cs_n), .miso(spi_miso),
        .next_rdata(next_rdata),
        .cmd_rw(cmd_rw), .cmd_addr(cmd_addr), .cmd_ch(cmd_ch),
        .wr_strobe(wr_s), .rd_strobe(rd_s), .wdata(wdata)
    );
 
    sc16is752_channel #(.DEF_DIV(DIV)) u_cha (
        .clk(clk), .rst(rst),
        .we(we_a), .re(re_a), .addr(cmd_addr), .wdata(wdata),
        .rdata(rd_a), .irq(irqa), .txd(txa), .rxd(rxa)
    );
 
    sc16is752_channel #(.DEF_DIV(DIV)) u_chb (
        .clk(clk), .rst(rst),
        .we(we_b), .re(re_b), .addr(cmd_addr), .wdata(wdata),
        .rdata(rd_b), .irq(irqb), .txd(txb), .rxd(rxb)
    );
endmodule