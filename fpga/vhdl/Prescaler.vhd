----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    27/11/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    Prescaler - Behavioral
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Divisor de frecuencia para el reloj del DAC (divide la frecuencia de
--   entrada clk100 entre 8, generando 12,5 MHz a partir de 100 MHz).
--
-- Dependencies:
--   Ninguna
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity Prescaler is
    Port(
        clk100 : in STD_LOGIC;
        nRST   : in STD_LOGIC;
        clkDiv : out STD_LOGIC
    );
end Prescaler;

architecture Behavioral of Prescaler is

    constant C_FIN_CUENTA : integer := 4 - 1; 
    
    signal contador : integer range 0 to C_FIN_CUENTA := 0;
    signal q_ant : STD_LOGIC := '0'; -- Registro interno que almacena el estado actual

begin

    process(clk100, nRST)
    begin
        if nRST = '0' then
            contador <= 0;
            q_ant    <= '0';     
        elsif rising_edge(clk100) then
            if contador = C_FIN_CUENTA then
                contador <= 0;
                q_ant <= not q_ant; -- Cambia el estado del registro interno
            else
                contador <= contador + 1;
            end if;   
        end if;
    end process;
    
    clkDiv <= q_ant;

end Behavioral;