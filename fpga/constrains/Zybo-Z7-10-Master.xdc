## Pmod JD (fila superior) -> Pmod AD1 (ADC)
set_property -dict { PACKAGE_PIN T14 IOSTANDARD LVCMOS33 } [get_ports { CS_0 }];      # JD1 (Pin 1)
set_property -dict { PACKAGE_PIN T15 IOSTANDARD LVCMOS33 } [get_ports { SDATA_0 }];   # JD2 (Pin 2)
set_property -dict { PACKAGE_PIN R14 IOSTANDARD LVCMOS33 } [get_ports { SCLK_0 }];    # JD4 (Pin 4)

## Pmod JE (fila superior) -> Pmod DA1 / DA2 (DAC)
set_property -dict { PACKAGE_PIN V12 IOSTANDARD LVCMOS33 } [get_ports { nSYNC }];     # JE1 (Pin 1 - ~SYNC)
set_property -dict { PACKAGE_PIN W16 IOSTANDARD LVCMOS33 } [get_ports { D1_0 }];      # JE2 (Pin 2 - Datos -> salida por A0)
set_property -dict { PACKAGE_PIN H15 IOSTANDARD LVCMOS33 } [get_ports { CLK_OUT_0 }];

## Pmod Header JC - Mando SNES
set_property -dict { PACKAGE_PIN V15   IOSTANDARD LVCMOS33 } [get_ports { snes_clock_0 }]; # JC1 (Pin 1)
set_property -dict { PACKAGE_PIN W15   IOSTANDARD LVCMOS33 } [get_ports { snes_latch_0 }]; # JC2 (Pin 2)
set_property -dict { PACKAGE_PIN T11   IOSTANDARD LVCMOS33 } [get_ports { snes_data_0 }];  # JC3 (Pin 3)
set_property PULLUP true [get_ports { snes_data_0 }] # JC4 (Pin 4 - SCLK)

## Pcam J2 - IMX219-77 Cámara & I2C
set_property -dict { PACKAGE_PIN G20 IOSTANDARD LVCMOS33 } [get_ports { CAM_GPIO[0] }];
set_property -dict { PACKAGE_PIN F20 IOSTANDARD LVCMOS33 } [get_ports { IIC_0_0_scl_io }];
set_property -dict { PACKAGE_PIN F19 IOSTANDARD LVCMOS33 } [get_ports { IIC_0_0_sda_io }];

## MIPI CSI-2 (Conector J2 - Zybo Z7-10)
set_property INTERNAL_VREF 0.6 [get_iobanks 35]

# Reloj HS (diferencial)
set_property -dict { PACKAGE_PIN J18   IOSTANDARD LVDS_25 } [get_ports { dphy_hs_clock_0_clk_p }];
set_property -dict { PACKAGE_PIN H18   IOSTANDARD LVDS_25 } [get_ports { dphy_hs_clock_0_clk_n }];

# Reloj LP
set_property -dict { PACKAGE_PIN H20   IOSTANDARD HSUL_12 } [get_ports { dphy_clk_lp_p_0 }];
set_property -dict { PACKAGE_PIN J19   IOSTANDARD HSUL_12 } [get_ports { dphy_clk_lp_n_0 }];

# Carril de datos 0 y 1 HS (diferenciales)
set_property -dict { PACKAGE_PIN M19   IOSTANDARD LVDS_25 } [get_ports { dphy_data_hs_p_0[0] }];
set_property -dict { PACKAGE_PIN M20   IOSTANDARD LVDS_25 } [get_ports { dphy_data_hs_n_0[0] }];
set_property -dict { PACKAGE_PIN L16   IOSTANDARD LVDS_25 } [get_ports { dphy_data_hs_p_0[1] }];
set_property -dict { PACKAGE_PIN L17   IOSTANDARD LVDS_25 } [get_ports { dphy_data_hs_n_0[1] }];

# Carril de datos 0 y 1 LP
set_property -dict { PACKAGE_PIN L19   IOSTANDARD HSUL_12 } [get_ports { dphy_data_lp_p_0[0] }];
set_property -dict { PACKAGE_PIN M18   IOSTANDARD HSUL_12 } [get_ports { dphy_data_lp_n_0[0] }];
set_property -dict { PACKAGE_PIN J20   IOSTANDARD HSUL_12 } [get_ports { dphy_data_lp_p_0[1] }];
set_property -dict { PACKAGE_PIN L20   IOSTANDARD HSUL_12 } [get_ports { dphy_data_lp_n_0[1] }];

## RGB LED (LD6 - Zybo Z7-10)
set_property -dict { PACKAGE_PIN V16 IOSTANDARD LVCMOS33 } [get_ports { rgb_led_0[0] }]; # LD6 Red
set_property -dict { PACKAGE_PIN F17 IOSTANDARD LVCMOS33 } [get_ports { rgb_led_0[1] }]; # LD6 Green
set_property -dict { PACKAGE_PIN M17 IOSTANDARD LVCMOS33 } [get_ports { rgb_led_0[2] }]; # LD6 Blue

## Switches (Zybo Z7-10)
set_property -dict { PACKAGE_PIN G15 IOSTANDARD LVCMOS33 } [get_ports { sw_0[0] }]; # SW0
set_property -dict { PACKAGE_PIN P15 IOSTANDARD LVCMOS33 } [get_ports { sw_0[1] }]; # SW1
set_property -dict { PACKAGE_PIN W13 IOSTANDARD LVCMOS33 } [get_ports { sw_0[2] }]; # SW2
set_property -dict { PACKAGE_PIN T16 IOSTANDARD LVCMOS33 } [get_ports { sw_0[3] }]; # SW3

## Pushbuttons (Zybo Z7-10)
set_property -dict { PACKAGE_PIN K18 IOSTANDARD LVCMOS33 } [get_ports { btn_0[0] }]; # BTN0
set_property -dict { PACKAGE_PIN P16 IOSTANDARD LVCMOS33 } [get_ports { btn_0[1] }]; # BTN1
set_property -dict { PACKAGE_PIN K19 IOSTANDARD LVCMOS33 } [get_ports { btn_0[2] }]; # BTN2
set_property -dict { PACKAGE_PIN Y16 IOSTANDARD LVCMOS33 } [get_ports { btn_0[3] }]; # BTN3

## LEDs verdes (Zybo Z7-10)
set_property -dict { PACKAGE_PIN M14 IOSTANDARD LVCMOS33 } [get_ports { leds_0[0] }]; # LD0
set_property -dict { PACKAGE_PIN M15 IOSTANDARD LVCMOS33 } [get_ports { leds_0[1] }]; # LD1
set_property -dict { PACKAGE_PIN G14 IOSTANDARD LVCMOS33 } [get_ports { leds_0[2] }]; # LD2
set_property -dict { PACKAGE_PIN D18 IOSTANDARD LVCMOS33 } [get_ports { leds_0[3] }]; # LD3

## RGB LED (LD6 - Zybo Z7-10)
set_property -dict { PACKAGE_PIN V16 IOSTANDARD LVCMOS33 } [get_ports { rgb_led_0[0] }]; # LD6 Red
set_property -dict { PACKAGE_PIN F17 IOSTANDARD LVCMOS33 } [get_ports { rgb_led_0[1] }]; # LD6 Green
set_property -dict { PACKAGE_PIN M17 IOSTANDARD LVCMOS33 } [get_ports { rgb_led_0[2] }]; # LD6 Blue