----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    03/12/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    Top_ADC - Structural
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Nivel superior estructural del subsistema ADC. Genera el pulso de muestreo
--   (100 kSPS por defecto) e integra ADC_Controller, fir_paso_bajo (conmutable
--   mediante fir_en), WriteCtrl_ADC, RAM1 y Procesado_ADC.
--
-- Dependencies:
--   ADC_Controller, fir_paso_bajo, WriteCtrl_ADC, RAM1, Procesado_ADC
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity Top_ADC is
    generic (
        CICLOS_MUESTREO : integer := 1000 -- 100 MHz / 1000 = 100 kSPS (163.8 ms por buffer)
    );
    port (
        clk100    : in  std_logic;
        nRST      : in  std_logic;
        SDATA     : in  std_logic;
        CS        : out std_logic;
        SCLK      : out std_logic;
        START     : in  std_logic;
        fir_en    : in  std_logic := '0';
        addr_rd   : in  std_logic_vector(13 downto 0);
        data_rd   : out std_logic_vector(11 downto 0);
        full      : out std_logic;
        mav_out   : out std_logic_vector(11 downto 0);
        freq_hz   : out std_logic_vector(19 downto 0);
        proc_done : out std_logic
    );
end entity Top_ADC;

architecture Structural of Top_ADC is
    signal drdy_int    : std_logic;
    signal data_adc    : std_logic_vector(11 downto 0);
    signal drdy_fir    : std_logic;
    signal data_fir    : std_logic_vector(11 downto 0);
    signal fir_clear   : std_logic;
    signal drdy_mux    : std_logic;
    signal data_mux    : std_logic_vector(11 downto 0);
    signal wr_en_int   : std_logic;
    signal addr_wr_int : std_logic_vector(13 downto 0);
    signal full_int    : std_logic;
    signal start_pulse : std_logic := '0';
    signal cnt_fs      : integer range 0 to CICLOS_MUESTREO - 1 := 0;
begin

    fir_clear <= not START;

    -- Generador de frecuencia de muestreo (100 kSPS) mientras START = '1' y no este lleno
    process(clk100, nRST)
    begin
        if nRST = '0' then
            cnt_fs      <= 0;
            start_pulse <= '0';
        elsif rising_edge(clk100) then
            start_pulse <= '0';
            if START = '1' and full_int = '0' then
                if cnt_fs = 0 then
                    start_pulse <= '1';
                    cnt_fs      <= cnt_fs + 1;
                elsif cnt_fs = CICLOS_MUESTREO - 1 then
                    cnt_fs <= 0;
                else
                    cnt_fs <= cnt_fs + 1;
                end if;
            else
                cnt_fs <= 0;
            end if;
        end if;
    end process;

    ADC_control : entity work.ADC_Controller
        port map (
            clk100   => clk100,
            nRST     => nRST,
            SDATA    => SDATA,
            START    => start_pulse,
            CS       => CS,
            DATA_OUT => data_adc,
            SCLK     => SCLK,
            DRDY     => drdy_int
        );

    ADC_fir : entity work.fir_paso_bajo
        port map (
            clk100    => clk100,
            nRST      => nRST,
            clear     => fir_clear,
            drdy_in   => drdy_int,
            data_in   => data_adc,
            valid_out => drdy_fir,
            data_out  => data_fir
        );

    -- Seleccion entre senal cruda (fir_en = '0') o filtrada por FIR (fir_en = '1')
    drdy_mux <= drdy_fir when fir_en = '1' else drdy_int;
    data_mux <= data_fir when fir_en = '1' else data_adc;

    ADC_write : entity work.WriteCtrl_ADC
        port map (
            clk100  => clk100,
            nRST    => nRST,
            START   => START,
            DRDY    => drdy_mux,
            wr_en   => wr_en_int,
            addr_wr => addr_wr_int,
            full    => full_int
        );

    ADC_RAM : entity work.RAM1
        port map (
            clk100   => clk100,
            wr_en    => wr_en_int,
            addr_rd  => addr_rd,
            addr_wr  => addr_wr_int,
            data_in  => data_mux,
            data_out => data_rd
        );

    ADC_proc : entity work.Procesado_ADC
        port map (
            clk100    => clk100,
            nRST      => nRST,
            START     => START,
            DRDY      => drdy_mux,
            DATA_IN   => data_mux,
            mav_out   => mav_out,
            freq_hz   => freq_hz,
            proc_done => proc_done
        );

    full <= full_int;

end architecture Structural;