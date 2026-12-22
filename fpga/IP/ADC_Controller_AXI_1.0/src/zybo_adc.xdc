## Pmod JD (fila superior) -> Pmod AD1
set_property -dict { PACKAGE_PIN T14 IOSTANDARD LVCMOS33 } [get_ports { CS_0 }];    # JD1 (Pin 1)
set_property -dict { PACKAGE_PIN T15 IOSTANDARD LVCMOS33 } [get_ports { SDATA_0 }]; # JD2 (Pin 2)
set_property -dict { PACKAGE_PIN R14 IOSTANDARD LVCMOS33 } [get_ports { SCLK_0 }];  # JD4 (Pin 4)