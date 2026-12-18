// ============================================================
// sc16_txn : one SC16IS752 register access over SPI
//   write : [cmd = {0,A,CH,0}] [data]         (CS low for both bytes)
//   read  : [cmd = {1,A,CH,0}] [dummy 0x00]   -> rdata = returned byte
// Uses spi_master for the byte transfers.
// ============================================================
module sc16_txn (
    input  wire       clk,
    input  wire       rst,
    input  wire       req,          // 1 clk pulse: start transaction
    input  wire       rw,           // 1 = read, 0 = write
    input  wire [3:0] addr,
    input  wire [1:0] ch,           // 00 = channel A, 01 = channel B
    input  wire [7:0] wdata,
    output reg        done,         // 1 clk pulse when finished
    output reg  [7:0] rdata,
    // spi_master interface
    output reg        m_start,
    output reg        m_hold,
    output reg  [7:0] m_tx,
    input  wire       m_done,
    input  wire [7:0] m_rx
);
    localparam [1:0] T_IDLE = 2'd0, T_CMD = 2'd1, T_DATA = 2'd2;
 
    reg [1:0] st     = T_IDLE;
    reg       rw_r   = 1'b0;
    reg [7:0] wdata_r = 8'd0;
 
    always @(posedge clk) begin
        m_start <= 1'b0;
        done    <= 1'b0;
        if (rst) begin
            st      <= T_IDLE;
            m_hold  <= 1'b0;
            m_tx    <= 8'd0;
            rdata   <= 8'd0;
            rw_r    <= 1'b0;
            wdata_r <= 8'd0;
        end else begin
            case (st)
                T_IDLE: if (req) begin
                    rw_r    <= rw;
                    wdata_r <= wdata;
                    m_tx    <= {rw, addr, ch, 1'b0};   // SC16IS752 command byte
                    m_hold  <= 1'b1;                   // keep CS low for data byte
                    m_start <= 1'b1;
                    st      <= T_CMD;
                end
 
                T_CMD: if (m_done) begin
                    m_tx    <= rw_r ? 8'h00 : wdata_r;
                    m_hold  <= 1'b0;                   // release CS after data byte
                    m_start <= 1'b1;
                    st      <= T_DATA;
                end
 
                T_DATA: if (m_done) begin
                    rdata <= m_rx;
                    done  <= 1'b1;
                    st    <= T_IDLE;
                end
 
                default: st <= T_IDLE;
            endcase
        end
    end
endmodule