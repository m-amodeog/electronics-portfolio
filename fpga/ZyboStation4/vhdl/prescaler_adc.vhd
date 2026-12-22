----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    03/12/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    PrescalerADC - Behavioral
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Divisor de frecuencia habilitable para el reloj del ADC (divide clk100 de
--   100 MHz entre 6 mediante conmutacion cada 3 ciclos cuando en='1', generando
--   16.67 MHz y reiniciandose a cero cuando en='0').
--
-- Dependencies:
--   Ninguna
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity PrescalerADC is
    Port(
        clk100 : in  STD_LOGIC; -- Reloj base de la FPGA (100 MHz)
        nRST   : in  STD_LOGIC; -- Reset asincrono activo en bajo
        en     : in  STD_LOGIC; -- Habilitacion: solo genera reloj cuando la FSM esta en SHIFTING
        clkDiv : out STD_LOGIC  -- Reloj dividido (16.67 MHz) para el ADC
    );
end PrescalerADC;

architecture Behavioral of PrescalerADC is
    -- 3 ciclos en alto + 3 ciclos en bajo = 6 ciclos de 100 MHz -> 16.67 MHz
    constant C_FIN_CUENTA : integer := 3 - 1;
    signal contador : integer range 0 to C_FIN_CUENTA := 0;
    signal q_ant    : STD_LOGIC := '0'; -- Almacena el nivel actual del reloj dividido
begin

    process(clk100, nRST)
    begin
        if nRST = '0' then
            contador <= 0;
            q_ant    <= '0';
        elsif rising_edge(clk100) then
            if en = '1' then
                -- Cuenta 3 ciclos de clk100 y conmuta la salida
                if contador = C_FIN_CUENTA then
                    contador <= 0;
                    q_ant    <= not q_ant;
                else
                    contador <= contador + 1;
                end if;
            else
                -- Si no esta habilitado, se reinicia a 0 para evitar glitches al arrancar
                contador <= 0;
                q_ant    <= '0';
            end if;
        end if;
    end process;

    clkDiv <= q_ant;

end Behavioral;