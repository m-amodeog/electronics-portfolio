----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    03/12/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    FSM_adc - Behavioral
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Maquina de estados (HOLD, FPORCH, SHIFTING, BPORCH) para el protocolo SPI
--   de lectura del Pmod AD1 (16 pulsos SCLK, control de CS, enShift y pulso
--   de validacion DRDY).
--
-- Dependencies:
--   Ninguna
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity FSM_adc is
    Port (
        START         : in  STD_LOGIC; -- Orden para iniciar una conversion
        nRST          : in  STD_LOGIC; -- Reset activo en bajo
        clk100        : in  STD_LOGIC; -- Reloj del sistema (100 MHz)
        clkDiv_enable : in  STD_LOGIC; -- Reloj lento procedente del prescaler
        CS            : out STD_LOGIC; -- Chip Select del ADC (activo en bajo)
        SCLK          : out STD_LOGIC; -- Reloj serie hacia el Pmod AD1
        DRDY          : out STD_LOGIC; -- Pulso de 1 ciclo indicando dato listo
        enShift       : out STD_LOGIC  -- Habilita el ShiftRegister y el Prescaler
    );
end FSM_adc;

architecture Behavioral of FSM_adc is
    -- Estados de la maquina segun el protocolo del Pmod AD1
    type estados_FSM is (HOLD, FPORCH, SHIFTING, BPORCH);
    signal est_act, est_sig : estados_FSM;

    signal cntData : integer range 0 to 16 := 0; -- Cuenta los 16 pulsos de SCLK (4 ceros + 12 bits)
    signal cntF    : integer range 0 to 2  := 0; -- Cuenta los 3 ciclos de espera en FPORCH

    constant cnt_FIN_CUENTA_FPORCH : integer := 2;  -- 3 ciclos de clk100 (0, 1, 2) = 30 ns
    constant C_FIN_CUENTA          : integer := 16; -- 16 pulsos completos de SCLK

    signal clkDiv_ant  : STD_LOGIC := '0'; -- Valor anterior de clkDiv_enable para detectar flancos
    signal en_SCLK_int : STD_LOGIC;        -- Permite sacar el reloj por el pin SCLK
begin

    -- Proceso secuencial: actualiza estado, detectores de flanco y contadores
    process(clk100, nRST)
    begin
        if nRST = '0' then
            est_act    <= HOLD;
            cntData    <= 0;
            cntF       <= 0;
            clkDiv_ant <= '0';
        elsif rising_edge(clk100) then
            est_act    <= est_sig;
            clkDiv_ant <= clkDiv_enable; -- Guarda el valor del ciclo anterior

            -- Contador de tiempo de estabilizacion tras bajar CS (FPORCH)
            if est_act = FPORCH then
                if cntF < cnt_FIN_CUENTA_FPORCH then
                    cntF <= cntF + 1;
                else
                    cntF <= 0;
                end if;
            else
                cntF <= 0;
            end if;

            -- Contador de bits: suma en flanco de bajada de clkDiv_enable
            -- Asi nos aseguramos de completar el pulso entero de SCLK antes de salir
            if est_act = SHIFTING then
                if clkDiv_enable = '0' and clkDiv_ant = '1' then
                    if cntData < C_FIN_CUENTA then
                        cntData <= cntData + 1;
                    else
                        cntData <= 0;
                    end if;
                end if;
            else
                cntData <= 0;
            end if;
        end if;
    end process;

    -- Proceso combinacional: calcula el siguiente estado y las salidas
    process(START, est_act, cntData, cntF)
    begin
        -- Valores por defecto para evitar latches
        est_sig     <= est_act;
        CS          <= '1';
        DRDY        <= '0';
        en_SCLK_int <= '0';
        enShift     <= '0';

        case est_act is
            -- Espera en reposo hasta recibir START = '1'
            when HOLD =>
                if START = '1' then
                    est_sig <= FPORCH;
                end if;

            -- Baja CS y espera 3 ciclos de clk100 antes de arrancar SCLK
            when FPORCH =>
                CS <= '0';
                if cntF = cnt_FIN_CUENTA_FPORCH then
                    est_sig <= SHIFTING;
                end if;

            -- Mantiene CS bajo, activa SCLK y captura los 16 bits
            when SHIFTING =>
                CS          <= '0';
                en_SCLK_int <= '1';
                enShift     <= '1';
                if cntData = C_FIN_CUENTA then
                    est_sig <= BPORCH;
                end if;

            -- Avisa durante 1 ciclo de clk100 que la muestra es valida y vuelve a HOLD
            when BPORCH =>
                CS      <= '0';
                DRDY    <= '1';
                est_sig <= HOLD;
        end case;
    end process;

    -- Solo saca el reloj dividido por SCLK cuando estamos en SHIFTING
    SCLK <= clkDiv_enable and en_SCLK_int;

end Behavioral;