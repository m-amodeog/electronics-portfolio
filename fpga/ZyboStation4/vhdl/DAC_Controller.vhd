----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    27/11/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    DAC_Controller - Structural
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Modulo estructural top del controlador DAC. Integra Prescaler, FSM y
--   ShiftRegister, e incluye enclavamiento de START para capturar pulsos de un
--   ciclo de clk100 hasta que la FSM abandona IDLE.
--
-- Dependencies:
--   Prescaler, FSM, ShiftRegister
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity DAC_Controller is
    port (
        clk100  : in  std_logic;
        nRST    : in  std_logic;
        
        SDATA   : in  std_logic_vector(11 downto 0);
        START   : in  std_logic;
        nSYNC   : out std_logic;
        D1      : out std_logic;
        CLK_OUT : out std_logic;
        DONE    : out std_logic
    );
end DAC_Controller;

architecture Structural of DAC_Controller is
    signal clkDiv    : std_logic;
    signal done_i    : std_logic;
    signal loadData  : std_logic;
    signal enShift   : std_logic;
    signal start_lat : std_logic;   -- START ensanchado hasta que la FSM lo atiende
begin
    DAC_presc : entity work.Prescaler
        port map (clk100 => clk100, nRST => nRST, clkDiv => clkDiv);

    DAC_fsm : entity work.FSM
        port map (START => start_lat, nRST => nRST, clkDiv => clkDiv,
                  DONE => done_i, LoadData => loadData,
                  enShift => enShift, nSYNC => nSYNC);

    DAC_shift : entity work.ShiftRegister
        port map (DATA1 => SDATA, LoadData => loadData,
                  enShift => enShift, clkDiv => clkDiv, D1 => D1);

    -- Memoriza el pulso de START (1 ciclo de clk100) hasta que la FSM sale de IDLE.
    -- Si START se mantiene a 1 (registro AXI), start_lat tambien, como antes.
    process (clk100, nRST)
    begin
        if nRST = '0' then
            start_lat <= '0';
        elsif rising_edge(clk100) then
            if START = '1' then
                start_lat <= '1';
            elsif done_i = '0' then
                start_lat <= '0';
            end if;
        end if;
    end process;

    CLK_OUT <= clkDiv;
    DONE    <= done_i;
end Structural;