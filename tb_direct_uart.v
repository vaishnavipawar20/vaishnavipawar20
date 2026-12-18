// ============================================================
// tb_direct_uart : tests direct_uart_top (no SPI)
//   - decodes what the FPGA sends on uart_tx_pin
//   - drives uart_rx_pin like a PC typing "Hi" + CR
//   - PASS if banner appears and "Hi\r\n" is echoed
// ============================================================
`timescale 1ns/1ps
module tb_direct_uart;
    reg  clk = 1'b0;
    reg  rst_n = 1'b0;
    reg  key0_n = 1'b1;
    reg  uart_rx_pin = 1'b1;
    wire uart_tx_pin;
    wire [4:0] led_n;
 
    localparam integer BIT_NS = 8680;   // 115200 baud
 
    direct_uart_top #(.DEBOUNCE_CNT(20)) dut (
        .clk50(clk), .rst_n(rst_n), .key0_n(key0_n),
        .uart_rx_pin(uart_rx_pin), .uart_tx_pin(uart_tx_pin), .led_n(led_n)
    );
 
    always #10 clk = ~clk;              // 50 MHz
 
    // ---------------- monitor (FPGA TX) ----------------
    reg [7:0] rxq [0:8191];
    integer   nrx = 0;
    integer   b;
    reg [7:0] sh;
    initial begin : tx_monitor
        forever begin
            @(negedge uart_tx_pin);
            #(BIT_NS/2);
            for (b = 0; b < 8; b = b + 1) begin
                #BIT_NS;
                sh[b] = uart_tx_pin;
            end
            #BIT_NS;
            rxq[nrx] = sh;
            nrx = nrx + 1;
        end
    end
 
    // ---------------- driver (FPGA RX) ----------------
    task send_byte(input [7:0] d);
        integer i;
        begin
            uart_rx_pin = 1'b0;  #BIT_NS;
            for (i = 0; i < 8; i = i + 1) begin
                uart_rx_pin = d[i]; #BIT_NS;
            end
            uart_rx_pin = 1'b1;  #BIT_NS;
        end
    endtask
 
    integer k, found_banner, found_echo;
    reg [8*27-1:0] want;
 
    initial begin
        #100 rst_n = 1'b1;
        #4_000_000;                      // banner ~31 chars * 87 us = 2.7 ms
        $display("---- after power-up: %0d bytes ----", nrx);
        for (k = 0; k < nrx; k = k + 1) $write("%c", rxq[k]);
 
        send_byte("H");
        send_byte("i");
        send_byte(8'h0D);                // CR
        #2_000_000;
 
        // KEY0 press -> banner again
        key0_n = 1'b0; #2000; key0_n = 1'b1;
        #4_000_000;
 
        $display("\n---- end of test: %0d bytes ----", nrx);
        for (k = 0; k < nrx; k = k + 1) $write("%c", rxq[k]);
        $display("");
 
        found_banner = 0;
        found_echo   = 0;
        for (k = 0; k + 26 < nrx; k = k + 1) begin
            if (rxq[k]=="F" && rxq[k+1]=="P" && rxq[k+2]=="G" && rxq[k+3]=="A")
                found_banner = found_banner + 1;
        end
        // echo of "Hi" + CR + LF, after the first banner
        for (k = 0; k + 3 < nrx; k = k + 1) begin
            if (rxq[k]=="H" && rxq[k+1]=="i" && rxq[k+2]==8'h0D && rxq[k+3]==8'h0A)
                found_echo = found_echo + 1;
        end
 
        $display("banner count = %0d (expect 2 : power-up + KEY0)", found_banner);
        $display("echo 'Hi\\r\\n' count = %0d (expect >= 1)", found_echo);
        if (found_banner >= 2 && found_echo >= 1) $display("RESULT: PASS");
        else                                       $display("RESULT: FAIL");
        $finish;
    end
endmodule