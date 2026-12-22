----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    03/12/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    RAM1 - Behavioral
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Memoria RAM parametrizable de doble puerto (escritura sincrona habilitada
--   por wr_en y lectura sincrona continua en addr_rd) sintetizable en BRAM
--   para almacenar muestras del ADC.
--
-- Dependencies:
--   Ninguna
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.numeric_std.all; -- Necesaria para usar UNSIGNED y TO_INTEGER

entity RAM1 is
    GENERIC(
        d_width    : INTEGER := 12; -- Ancho de cada dato en bits (12 bits del ADC/DAC)
        addr_width : INTEGER := 14  -- Ancho del bus de direcciones (2^14 = 16384 posiciones)
    );
    PORT(
        clk100   : IN  STD_LOGIC;                                   -- Reloj del sistema (100 MHz)
        wr_en    : IN  STD_LOGIC;                                   -- Habilitacion de escritura activa en alto
        addr_wr  : IN  STD_LOGIC_VECTOR(addr_width-1 DOWNTO 0);     -- Direccion de memoria donde escribir
        addr_rd  : IN  STD_LOGIC_VECTOR(addr_width-1 DOWNTO 0);     -- Direccion de memoria de donde leer
        data_in  : IN  STD_LOGIC_VECTOR(d_width-1 DOWNTO 0);        -- Dato de entrada a guardar (muestra del ADC)
        data_out : OUT STD_LOGIC_VECTOR(d_width-1 DOWNTO 0)         -- Dato leido de la memoria
    );
end RAM1;

architecture Behavioral of RAM1 is
    -- Definicion del tipo matriz: 16384 posiciones de 12 bits cada una
    type ram_type is array (0 to (2**addr_width) - 1) of std_logic_vector(d_width-1 downto 0);
    signal RAM : ram_type; -- Senal interna que representa la memoria
begin

    -- Proceso sincrono (sin reset para que Vivado la sintetice como BRAM fisica)
    process(clk100)
    begin
        if (clk100'EVENT AND clk100 = '1') THEN -- En cada flanco de subida de clk100
            -- Escritura sincrona: si wr_en esta activo, guarda data_in en la posicion addr_wr
            if (wr_en = '1') THEN
                ram(TO_INTEGER(UNSIGNED(addr_wr))) <= data_in;
            end if;

            -- Lectura sincrona: saca continuamente el dato almacenado en addr_rd
            data_out <= ram(TO_INTEGER(UNSIGNED(addr_rd)));
        end if;
    end process;

end Behavioral;