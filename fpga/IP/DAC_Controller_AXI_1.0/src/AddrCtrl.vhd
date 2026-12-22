----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    27/11/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    AddrCtrl - Structural
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Controlador estructural de direcciones de lectura para la RAM del DAC.
--   Integra detector de flanco sobre DONE, contador de direccion de 14 bits y
--   registro de generacion de START.
--
-- Dependencies:
--   det_flancoAdrC, contadorAdrControl, registerAdrControl
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity AddrCtrl is
    port (
        clk100  : in  std_logic;
        nRST    : in  std_logic;
        DONE    : in  std_logic;
        START   : out std_logic;
        addr_rd : out std_logic_vector(13 downto 0)
    );
end AddrCtrl;

architecture Structural of AddrCtrl is
    signal enCnt : std_logic;
begin
    Addr_det : entity work.det_flancoAdrC
        port map (clk100 => clk100, nRST => nRST, DONE => DONE, enCnt => enCnt);

    Addr_cnt : entity work.contadorAdrControl
        port map (clk100 => clk100, nRST => nRST, enCnt => enCnt, addr_rd => addr_rd);

    Addr_reg : entity work.registerAdrControl
        port map (clk100 => clk100, nRST => nRST, enCnt => enCnt, START => START);
end Structural;