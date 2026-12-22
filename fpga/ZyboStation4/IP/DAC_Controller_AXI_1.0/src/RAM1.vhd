----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    27/11/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    RAM1 - Behavioral
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Memoria RAM parametrizable de doble puerto (escritura sincrona habilitada
--   por wr_en y lectura continua en addr_rd) para almacenar muestras del DAC.
--
-- Dependencies:
--   Ninguna
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.numeric_std.all;


entity RAM1 is
    GENERIC(
        d_width : INTEGER := 12; --width of each data word
        addr_width : INTEGER := 14); --number of data words the memory can store
    PORT(
        clk100 : IN STD_LOGIC; --system clock
        wr_en : IN STD_LOGIC; --write enable
        addr_wr : IN STD_LOGIC_VECTOR(addr_width-1 DOWNTO 0); -- RANGE 0 TO size-1; --address to write
        addr_rd : IN STD_LOGIC_VECTOR(addr_width-1 DOWNTO 0); -- RANGE 0 TO size-1; --address to read 
        data_in : IN STD_LOGIC_VECTOR(d_width-1 DOWNTO 0); --input data to write
        data_out : OUT STD_LOGIC_VECTOR(d_width-1 DOWNTO 0)
); --output data read
end RAM1;

architecture Behavioral of RAM1 is
    type ram_type is array (0 to (2**addr_width) - 1) of std_logic_vector(d_width-1 downto 0);
    signal RAM : ram_type;
begin
process(clk100)
begin
    if(clk100'EVENT AND clk100 = '1') THEN
        if(wr_en = '1') THEN --write enable is asserted
        ram(TO_INTEGER(UNSIGNED(addr_wr))) <= data_in; --write input data into memory
    end if;
        data_out <= ram(TO_INTEGER(UNSIGNED(addr_rd))); --output data at the stored address
    end if;
end process;

end Behavioral;