----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    03/12/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    ADC_Controller - Structural
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Modulo estructural top del controlador ADC para el Pmod AD1. Integra
--   PrescalerADC (16.67 MHz), FSM_adc y ShiftRegister_ADC para capturar
--   muestras serie de 16 bits y entregar datos utiles de 12 bits con pulso DRDY.
--
-- Dependencies:
--   PrescalerADC, FSM_adc, ShiftRegister_ADC
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity ADC_Controller is
    port (
        clk100   : in  std_logic; -- Reloj base de 100 MHz
        nRST     : in  std_logic; -- Reset activo en bajo
        SDATA    : in  std_logic; -- Dato serie procedente del Pmod AD1
        START    : in  std_logic; -- Inicio de adquisicion
        CS       : out std_logic; -- Chip Select hacia el Pmod AD1
        SCLK     : out std_logic; -- Reloj serie hacia el Pmod AD1
        DRDY     : out std_logic; -- Pulso de dato listo hacia el resto del sistema
        DATA_OUT : out std_logic_vector(11 downto 0) -- Muestra digitalizada de 12 bits
    );
end ADC_Controller;

architecture Structural of ADC_Controller is
    signal clkDiv_enable : std_logic; -- Conecta la salida del prescaler con FSM y ShiftRegister
    signal enShift_int   : std_logic; -- Conecta la habilitacion de la FSM con Prescaler y ShiftRegister
begin

    -- 1. Divisor de frecuencia (100 MHz -> 16.67 MHz)
    ADC_presc : entity work.PrescalerADC
        port map (
            clk100 => clk100,
            nRST   => nRST,
            en     => enShift_int, -- Solo corre durante SHIFTING
            clkDiv => clkDiv_enable
        );

    -- 2. Maquina de estados que controla el protocolo del ADC
    ADC_fsm : entity work.FSM_adc
        port map (
            START         => START,
            clk100        => clk100,
            nRST          => nRST,
            clkDiv_enable => clkDiv_enable,
            CS            => CS,
            SCLK          => SCLK,
            DRDY          => DRDY,
            enShift       => enShift_int
        );

    -- 3. Registro de desplazamiento serie-paralelo (16 bits internos -> 12 bits utiles)
    ADC_shift : entity work.ShiftRegister_ADC
        port map (
            SDATA         => SDATA,
            nRST          => nRST,
            clk100        => clk100,
            clkDiv_enable => clkDiv_enable,
            enShift       => enShift_int,
            DATA_OUT      => DATA_OUT
        );

end Structural;