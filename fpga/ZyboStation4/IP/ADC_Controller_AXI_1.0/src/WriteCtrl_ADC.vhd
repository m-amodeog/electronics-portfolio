----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    03/12/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    WriteCtrl_ADC - Behavioral
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Controlador de direcciones y escritura para la adquisicion del ADC.
--   Genera wr_en e incrementa addr_wr (0..16383) en cada muestra valida
--   (DRDY='1') mientras START='1', activando full al completar las 16384
--   muestras y reiniciandose cuando START='0'.
--
-- Dependencies:
--   Ninguna
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.numeric_std.all;

entity WriteCtrl_ADC is
    port (
        clk100  : in  std_logic;
        nRST    : in  std_logic;
        START   : in  std_logic;
        DRDY    : in  std_logic;
        wr_en   : out std_logic;
        addr_wr : out std_logic_vector(13 downto 0);
        full    : out std_logic
    );
end WriteCtrl_ADC;

architecture Behavioral of WriteCtrl_ADC is
    signal contador : unsigned(13 downto 0) := (others => '0');
    signal lleno    : std_logic := '0';
begin

    process(clk100, nRST)
    begin
        if nRST = '0' then
            contador <= (others => '0');
            lleno    <= '0';
        elsif rising_edge(clk100) then
            if START = '0' then
                contador <= (others => '0');
                lleno    <= '0';
            elsif DRDY = '1' and lleno = '0' then
                if contador = to_unsigned(16383, 14) then
                    lleno <= '1';
                else
                    contador <= contador + 1;
                end if;
            end if;
        end if;
    end process;

    wr_en   <= '1' when (START = '1' and DRDY = '1' and lleno = '0') else '0';
    addr_wr <= std_logic_vector(contador);
    full    <= lleno;

end Behavioral;