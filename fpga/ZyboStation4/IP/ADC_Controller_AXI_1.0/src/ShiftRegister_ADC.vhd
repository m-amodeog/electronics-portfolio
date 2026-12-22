----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    03/12/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    ShiftRegister_ADC - Behavioral
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Registro de desplazamiento serie-paralelo de 16 bits para el Pmod AD1
--   (AD7476A). Muestrea SDATA en el flanco de subida de clkDiv_enable cuando
--   enShift esta activo y entrega los 12 bits utiles por DATA_OUT.
--
-- Dependencies:
--   Ninguna
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity ShiftRegister_ADC is
    Port (
        SDATA         : in  STD_LOGIC; -- Linea de datos serie que llega del Pmod AD1
        nRST          : in  STD_LOGIC; -- Reset activo en bajo
        enShift       : in  STD_LOGIC; -- Permiso de captura desde la FSM
        clk100        : in  STD_LOGIC; -- Reloj del sistema (100 MHz)
        clkDiv_enable : in  STD_LOGIC; -- Reloj del prescaler para muestrear en su flanco de subida
        DATA_OUT      : out STD_LOGIC_VECTOR(11 downto 0) -- Muestra final en paralelo (12 bits)
    );
end ShiftRegister_ADC;

architecture Behavioral of ShiftRegister_ADC is
    signal reg_temp   : STD_LOGIC_VECTOR(15 downto 0); -- Almacena la trama completa (4 ceros + 12 bits)
    signal clkDiv_ant : STD_LOGIC;                     -- Para detectar el flanco de subida de clkDiv_enable
begin

    p_shift: process(clk100, nRST)
    begin
        if nRST = '0' then
            reg_temp   <= (others => '0');
            clkDiv_ant <= '0';
        elsif rising_edge(clk100) then
            clkDiv_ant <= clkDiv_enable;

            -- Captura un bit por la derecha en cada flanco de subida del reloj dividido
            if enShift = '1' and clkDiv_enable = '1' and clkDiv_ant = '0' then
                reg_temp <= reg_temp(14 downto 0) & SDATA;
            end if;
        end if;
    end process;

    -- Descarta los 4 bits iniciales (ceros de cabecera del AD7476A) y saca los 12 bits utiles
    DATA_OUT <= reg_temp(11 downto 0);

end Behavioral;