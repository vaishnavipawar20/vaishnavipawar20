// ============================================================
// sc16is752_spi_slave : SC16IS752 SPI register/FIFO protocol (SPI mode 0)
//
//   Byte 1 (command), MSB first:
//     bit 7    R/W   (1 = read, 0 = write)
//     bit 6:3  A[3:0] register address (0000 = FIFO access)
//     bit 2:1  CH[1:0] channel (00 = A, 01 = B)
//     bit 0    don't care
//   Following bytes: data. CS low can carry several data bytes; they
//   keep using the same register (FIFO address -> FIFO streams).
//
//   SCLK idle low, data sampled on rising edge, changed on falling edge.
// ============================================================
module sc16is752_spi_slave (
    input  wire       clk,
    input  wire       rst,
    input  wire       sck,
    input  wire       mosi,
    input  wire       cs_n,
    output reg        miso,
    input  wire [7:0] next_rdata,      // byte to send for the next data phase
    output reg        cmd_rw,
    output reg  [3:0] cmd_addr,
    output reg  [1:0] cmd_ch,
    output reg        wr_strobe,       // 1 clk: data byte written
    output reg        rd_strobe,       // 1 clk: data byte read (FIFO pop)
    output reg  [7:0] wdata
);
    // synchronizers (2 flops) + 1 delay flop for edge detection
    reg [2:0] sck_q  = 3'b000;
    reg [1:0] mosi_q = 2'b00;
    reg [1:0] cs_q   = 2'b11;
 
    always @(posedge clk) begin
        sck_q  <= {sck_q[1:0], sck};
        mosi_q <= {mosi_q[0], mosi};
        cs_q   <= {cs_q[0], cs_n};
    end
 
    wire       sck_rise = sck_q[1] & ~sck_q[2];
    wire       sck_fall = ~sck_q[1] & sck_q[2];
    wire       sel      = ~cs_q[1];
    wire [7:0] rx_byte  = {rx_sh[6:0], mosi_q[1]};
 
    reg [2:0] bitcnt = 3'd0;
    reg       is_cmd = 1'b1;
    reg [7:0] rx_sh   = 8'd0;
    reg [7:0] tx_sh   = 8'd0;
 
    always @(posedge clk) begin
        wr_strobe <= 1'b0;
        rd_strobe <= 1'b0;
 
        if (rst || !sel) begin
            bitcnt <= 3'd0;
            is_cmd <= 1'b1;
        end else begin
            if (sck_rise) begin
                rx_sh  <= {rx_sh[6:0], mosi_q[1]};
                bitcnt <= bitcnt + 3'd1;
                if (bitcnt == 3'd7) begin           // full byte received
                    if (is_cmd) begin
                        cmd_rw   <= rx_byte[7];
                        cmd_addr <= rx_byte[6:3];
                        cmd_ch   <= rx_byte[2:1];
                        is_cmd   <= 1'b0;
                    end else begin
                        wdata     <= rx_byte;
                        wr_strobe <= ~cmd_rw;
                        rd_strobe <= cmd_rw;
                    end
                end
            end
 
            if (sck_fall) begin
                if (bitcnt == 3'd0) begin           // byte boundary: load next byte
                    tx_sh <= next_rdata;
                    miso  <= next_rdata[7];
                end else begin
                    tx_sh <= {tx_sh[6:0], 1'b0};
                    miso  <= tx_sh[6];
                end
            end
        end
    end
endmodule