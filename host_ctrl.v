// ============================================================
// host_ctrl : application that drives the SC16IS752 over SPI
//   1. power-on wait (~1.3 ms)
//   2. init: 115200 8N1, FIFO on, RX interrupt enable
//   3. banner message, and again on every KEY0 press
//   4. echo loop: poll LSR -> read RHR -> write THR
//      (CR is echoed as CR+LF so the serial monitor starts a new line)
// ============================================================
module host_ctrl (
    input  wire       clk,
    input  wire       rst,
    input  wire       banner_req,     // 1 clk pulse: send banner
    output reg        txn_req,
    output reg        txn_rw,
    output reg  [3:0] txn_addr,
    output reg  [1:0] txn_ch,
    output reg  [7:0] txn_wdata,
    input  wire       txn_done,
    input  wire [7:0] txn_rdata,
    output reg        init_done,
    output reg        rx_pulse,       // activity (for LED)
    output reg        tx_pulse        // activity (for LED)
);
    localparam [3:0] S_POR        = 4'd0,
                     S_INIT_REQ   = 4'd1,
                     S_INIT_WAIT  = 4'd2,
                     S_LSR_REQ    = 4'd3,
                     S_LSR_WAIT   = 4'd4,
                     S_RHR_REQ    = 4'd5,
                     S_RHR_WAIT   = 4'd6,
                     S_SPACE_REQ  = 4'd7,
                     S_SPACE_WAIT = 4'd8,
                     S_THR_REQ    = 4'd9,
                     S_THR_WAIT   = 4'd10,
                     S_BANNER     = 4'd11;
 
    localparam integer N_INIT = 7;
 
    reg [3:0]  state          = S_POR;
    reg [15:0] por_cnt        = 16'd0;
    reg [2:0]  init_idx       = 3'd0;
    reg [7:0]  ch_byte        = 8'd0;
    reg [5:0]  msg_idx        = 6'd0;
    reg        banner_mode    = 1'b0;
    reg        banner_pending = 1'b0;
 
    // Register writes done at start-up: {addr[3:0], ch[1:0], data[7:0]}
    function [13:0] init_entry;
        input [2:0] i;
        begin
            case (i)
                3'd0: init_entry = {4'h3, 2'd0, 8'h80};  // LCR  DLAB = 1
                3'd1: init_entry = {4'h0, 2'd0, 8'h1B};  // DLL  27 -> 115200 @ 50 MHz
                3'd2: init_entry = {4'h1, 2'd0, 8'h00};  // DLH  0
                3'd3: init_entry = {4'h3, 2'd0, 8'h03};  // LCR  8N1, DLAB = 0
                3'd4: init_entry = {4'h2, 2'd0, 8'h07};  // FCR  FIFO on, flush RX/TX
                3'd5: init_entry = {4'h4, 2'd0, 8'h00};  // MCR  normal mode
                3'd6: init_entry = {4'h1, 2'd0, 8'h01};  // IER  RX data interrupt
                default: init_entry = 14'd0;
            endcase
        end
    endfunction
 
    // Banner text, 0x00 = end of text
    function [7:0] banner_char;
        input [5:0] i;
        begin
            case (i)
                6'd0:  banner_char = 8'h0D;
                6'd1:  banner_char = 8'h0A;
                6'd2:  banner_char = "S";
                6'd3:  banner_char = "C";
                6'd4:  banner_char = "1";
                6'd5:  banner_char = "6";
                6'd6:  banner_char = "I";
                6'd7:  banner_char = "S";
                6'd8:  banner_char = "7";
                6'd9:  banner_char = "5";
                6'd10: banner_char = "2";
                6'd11: banner_char = " ";
                6'd12: banner_char = "R";
                6'd13: banner_char = "T";
                6'd14: banner_char = "L";
                6'd15: banner_char = " ";
                6'd16: banner_char = "r";
                6'd17: banner_char = "e";
                6'd18: banner_char = "a";
                6'd19: banner_char = "d";
                6'd20: banner_char = "y";
                6'd21: banner_char = " ";
                6'd22: banner_char = "o";
                6'd23: banner_char = "n";
                6'd24: banner_char = " ";
                6'd25: banner_char = "E";
                6'd26: banner_char = "P";
                6'd27: banner_char = "4";
                6'd28: banner_char = "C";
                6'd29: banner_char = "E";
                6'd30: banner_char = "6";
                6'd31: banner_char = "E";
                6'd32: banner_char = "2";
                6'd33: banner_char = "2";
                6'd34: banner_char = "C";
                6'd35: banner_char = "8";
                6'd36: banner_char = "N";
                6'd37: banner_char = 8'h0D;
                6'd38: banner_char = 8'h0A;
                6'd39: banner_char = "T";
                6'd40: banner_char = "y";
                6'd41: banner_char = "p";
                6'd42: banner_char = "e";
                6'd43: banner_char = " ";
                6'd44: banner_char = "t";
                6'd45: banner_char = "o";
                6'd46: banner_char = " ";
                6'd47: banner_char = "e";
                6'd48: banner_char = "c";
                6'd49: banner_char = "h";
                6'd50: banner_char = "o";
                6'd51: banner_char = ".";
                6'd52: banner_char = 8'h0D;
                6'd53: banner_char = 8'h0A;
                default: banner_char = 8'h00;
            endcase
        end
    endfunction
 
    always @(posedge clk) begin
        txn_req  <= 1'b0;
        rx_pulse <= 1'b0;
        tx_pulse <= 1'b0;
 
        if (rst) begin
            state          <= S_POR;
            por_cnt        <= 16'd0;
            init_idx       <= 3'd0;
            ch_byte        <= 8'd0;
            msg_idx        <= 6'd0;
            banner_mode    <= 1'b0;
            banner_pending <= 1'b0;
            init_done      <= 1'b0;
            txn_rw         <= 1'b0;
            txn_addr       <= 4'd0;
            txn_ch         <= 2'd0;
            txn_wdata      <= 8'd0;
        end else begin
            if (banner_req) banner_pending <= 1'b1;
 
            case (state)
                S_POR: begin
                    if (por_cnt == 16'hFFFF) state <= S_INIT_REQ;
                    else                     por_cnt <= por_cnt + 16'd1;
                end
 
                S_INIT_REQ: begin
                    {txn_addr, txn_ch, txn_wdata} <= init_entry(init_idx);
                    txn_rw  <= 1'b0;
                    txn_req <= 1'b1;
                    state   <= S_INIT_WAIT;
                end
 
                S_INIT_WAIT: if (txn_done) begin
                    if (init_idx == N_INIT - 1) begin
                        init_done      <= 1'b1;
                        banner_pending <= 1'b0;
                        banner_mode    <= 1'b1;
                        msg_idx        <= 6'd0;
                        state          <= S_BANNER;
                    end else begin
                        init_idx <= init_idx + 3'd1;
                        state    <= S_INIT_REQ;
                    end
                end
 
                // ---------- banner: one character at a time ----------
                S_BANNER: begin
                    if (banner_char(msg_idx) == 8'h00) begin
                        banner_mode <= 1'b0;
                        state       <= S_LSR_REQ;
                    end else begin
                        ch_byte <= banner_char(msg_idx);
                        msg_idx <= msg_idx + 6'd1;
                        state   <= S_SPACE_REQ;
                    end
                end
 
                // ---------- echo loop ----------
                S_LSR_REQ: begin
                    if (banner_pending) begin
                        banner_pending <= 1'b0;
                        banner_mode    <= 1'b1;
                        msg_idx        <= 6'd0;
                        state          <= S_BANNER;
                    end else begin
                        txn_addr  <= 4'd5;          // LSR
                        txn_ch    <= 2'd0;
                        txn_rw    <= 1'b1;
                        txn_wdata <= 8'd0;
                        txn_req   <= 1'b1;
                        state     <= S_LSR_WAIT;
                    end
                end
 
                S_LSR_WAIT: if (txn_done) begin
                    state <= txn_rdata[0] ? S_RHR_REQ : S_LSR_REQ;   // DR bit
                end
 
                S_RHR_REQ: begin
                    txn_addr  <= 4'd0;              // RHR (FIFO read)
                    txn_ch    <= 2'd0;
                    txn_rw    <= 1'b1;
                    txn_wdata <= 8'd0;
                    txn_req   <= 1'b1;
                    rx_pulse  <= 1'b1;
                    state     <= S_RHR_WAIT;
                end
 
                S_RHR_WAIT: if (txn_done) begin
                    ch_byte <= txn_rdata;
                    state   <= S_SPACE_REQ;
                end
 
                S_SPACE_REQ: begin
                    txn_addr  <= 4'd8;              // TXLVL
                    txn_ch    <= 2'd0;
                    txn_rw    <= 1'b1;
                    txn_wdata <= 8'd0;
                    txn_req   <= 1'b1;
                    state     <= S_SPACE_WAIT;
                end
 
                S_SPACE_WAIT: if (txn_done) begin
                    state <= (txn_rdata != 8'd0) ? S_THR_REQ : S_SPACE_REQ;
                end
 
                S_THR_REQ: begin
                    txn_addr  <= 4'd0;              // THR (FIFO write)
                    txn_ch    <= 2'd0;
                    txn_rw    <= 1'b0;
                    txn_wdata <= ch_byte;
                    txn_req   <= 1'b1;
                    tx_pulse  <= 1'b1;
                    state     <= S_THR_WAIT;
                end
 
                S_THR_WAIT: if (txn_done) begin
                    if (!banner_mode && ch_byte == 8'h0D) begin
                        ch_byte <= 8'h0A;           // echo CR as CR+LF
                        state   <= S_SPACE_REQ;
                    end else if (banner_mode) begin
                        state   <= S_BANNER;
                    end else begin
                        state   <= S_LSR_REQ;
                    end
                end
 
                default: state <= S_POR;
            endcase
        end
    end
endmodule