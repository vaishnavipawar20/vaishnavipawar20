#set_global_assignment -name FAMILY "Cyclone IV E"

#set_global_assignment -name DEVICE EP4CE6E22C8

#set_global_assignment -name TOP_LEVEL_ENTITY direct_uart_top



set_location_assignment PIN_24 -to clk50

set_location_assignment PIN_88 -to rst_n

set_location_assignment PIN_11  -to led_n[0]

set_location_assignment PIN_7 -to led_n[1]

set_location_assignment PIN_3  -to led_n[2]

set_location_assignment PIN_2 -to led_n[3]

set_location_assignment PIN_1  -to led_n[4]

set_location_assignment PIN_10 -to uart_tx_pinr

set_location_assignment PIN_23 -to uart_rx_pin

set_location_assignment PIN_114 -to key0_n



set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to led_n[4]

set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -toled_n[3]

set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to led_n[2]

set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to led_n[1]

set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to led_n[0]

set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to uart_tx_pin

set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to uart_rx_pin

set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to key0_n

set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to rst_n

set_instance_assignment -name IO_STANDARD "3.3-V LVTTL" -to clk50