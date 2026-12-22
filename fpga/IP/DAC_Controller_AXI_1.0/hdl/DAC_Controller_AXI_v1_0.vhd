----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    27/11/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    DAC_Controller_AXI_v1_0 - arch_imp
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Nivel superior del IP AXI4-Lite para el DAC. Instancia y conecta la
--   interfaz esclava DAC_Controller_AXI_v1_0_DAC_AXI con las senales de
--   reloj, reset y salida serie hacia el DAC.
--
-- Dependencies:
--   DAC_Controller_AXI_v1_0_DAC_AXI
----------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity DAC_Controller_AXI_v1_0 is
	generic (
		-- Users to add parameters here

		-- User parameters ends
		-- Do not modify the parameters beyond this line


		-- Parameters of Axi Slave Bus Interface DAC_AXI
		C_DAC_AXI_DATA_WIDTH	: integer	:= 32;
		C_DAC_AXI_ADDR_WIDTH	: integer	:= 4
	);
	port (
		-- Users to add ports here
        nSYNC      : out std_logic;
        D1         : out std_logic;
        CLK_OUT    : out std_logic;

		-- User ports ends
		-- Do not modify the ports beyond this line


		-- Ports of Axi Slave Bus Interface DAC_AXI
		dac_axi_aclk	: in std_logic;
		dac_axi_aresetn	: in std_logic;
		dac_axi_awaddr	: in std_logic_vector(C_DAC_AXI_ADDR_WIDTH-1 downto 0);
		dac_axi_awprot	: in std_logic_vector(2 downto 0);
		dac_axi_awvalid	: in std_logic;
		dac_axi_awready	: out std_logic;
		dac_axi_wdata	: in std_logic_vector(C_DAC_AXI_DATA_WIDTH-1 downto 0);
		dac_axi_wstrb	: in std_logic_vector((C_DAC_AXI_DATA_WIDTH/8)-1 downto 0);
		dac_axi_wvalid	: in std_logic;
		dac_axi_wready	: out std_logic;
		dac_axi_bresp	: out std_logic_vector(1 downto 0);
		dac_axi_bvalid	: out std_logic;
		dac_axi_bready	: in std_logic;
		dac_axi_araddr	: in std_logic_vector(C_DAC_AXI_ADDR_WIDTH-1 downto 0);
		dac_axi_arprot	: in std_logic_vector(2 downto 0);
		dac_axi_arvalid	: in std_logic;
		dac_axi_arready	: out std_logic;
		dac_axi_rdata	: out std_logic_vector(C_DAC_AXI_DATA_WIDTH-1 downto 0);
		dac_axi_rresp	: out std_logic_vector(1 downto 0);
		dac_axi_rvalid	: out std_logic;
		dac_axi_rready	: in std_logic
	);
end DAC_Controller_AXI_v1_0;

architecture arch_imp of DAC_Controller_AXI_v1_0 is

	-- component declaration
	component DAC_Controller_AXI_v1_0_DAC_AXI is
		generic (
		C_S_AXI_DATA_WIDTH	: integer	:= 32;
		C_S_AXI_ADDR_WIDTH	: integer	:= 4
		);
		port (
        nSYNC   : out std_logic;
        D1      : out std_logic;
        CLK_OUT : out std_logic;

		S_AXI_ACLK	: in std_logic;
		S_AXI_ARESETN	: in std_logic;
		S_AXI_AWADDR	: in std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
		S_AXI_AWPROT	: in std_logic_vector(2 downto 0);
		S_AXI_AWVALID	: in std_logic;
		S_AXI_AWREADY	: out std_logic;
		S_AXI_WDATA	: in std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
		S_AXI_WSTRB	: in std_logic_vector((C_S_AXI_DATA_WIDTH/8)-1 downto 0);
		S_AXI_WVALID	: in std_logic;
		S_AXI_WREADY	: out std_logic;
		S_AXI_BRESP	: out std_logic_vector(1 downto 0);
		S_AXI_BVALID	: out std_logic;
		S_AXI_BREADY	: in std_logic;
		S_AXI_ARADDR	: in std_logic_vector(C_S_AXI_ADDR_WIDTH-1 downto 0);
		S_AXI_ARPROT	: in std_logic_vector(2 downto 0);
		S_AXI_ARVALID	: in std_logic;
		S_AXI_ARREADY	: out std_logic;
		S_AXI_RDATA	: out std_logic_vector(C_S_AXI_DATA_WIDTH-1 downto 0);
		S_AXI_RRESP	: out std_logic_vector(1 downto 0);
		S_AXI_RVALID	: out std_logic;
		S_AXI_RREADY	: in std_logic
		);
	end component DAC_Controller_AXI_v1_0_DAC_AXI;

begin

-- Instantiation of Axi Bus Interface DAC_AXI
DAC_Controller_AXI_v1_0_DAC_AXI_inst : DAC_Controller_AXI_v1_0_DAC_AXI
	generic map (
		C_S_AXI_DATA_WIDTH	=> C_DAC_AXI_DATA_WIDTH,
		C_S_AXI_ADDR_WIDTH	=> C_DAC_AXI_ADDR_WIDTH
	)
	port map (
        nSYNC   => nSYNC,
        D1      => D1,
        CLK_OUT => CLK_OUT,
        
		S_AXI_ACLK	=> dac_axi_aclk,
		S_AXI_ARESETN	=> dac_axi_aresetn,
		S_AXI_AWADDR	=> dac_axi_awaddr,
		S_AXI_AWPROT	=> dac_axi_awprot,
		S_AXI_AWVALID	=> dac_axi_awvalid,
		S_AXI_AWREADY	=> dac_axi_awready,
		S_AXI_WDATA	=> dac_axi_wdata,
		S_AXI_WSTRB	=> dac_axi_wstrb,
		S_AXI_WVALID	=> dac_axi_wvalid,
		S_AXI_WREADY	=> dac_axi_wready,
		S_AXI_BRESP	=> dac_axi_bresp,
		S_AXI_BVALID	=> dac_axi_bvalid,
		S_AXI_BREADY	=> dac_axi_bready,
		S_AXI_ARADDR	=> dac_axi_araddr,
		S_AXI_ARPROT	=> dac_axi_arprot,
		S_AXI_ARVALID	=> dac_axi_arvalid,
		S_AXI_ARREADY	=> dac_axi_arready,
		S_AXI_RDATA	=> dac_axi_rdata,
		S_AXI_RRESP	=> dac_axi_rresp,
		S_AXI_RVALID	=> dac_axi_rvalid,
		S_AXI_RREADY	=> dac_axi_rready
	);

	-- Add user logic here

	-- User logic ends

end arch_imp;