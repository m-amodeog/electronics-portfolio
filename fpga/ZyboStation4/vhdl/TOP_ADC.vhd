library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity Top_ADC is
    port (
        clk100   : in  std_logic;
        nRST     : in  std_logic;

        -- Pines fisicos hacia el Pmod AD1
        SDATA    : in  std_logic;
        CS       : out std_logic;
        SCLK     : out std_logic;

        -- Control y lectura desde AXI-Lite
        START    : in  std_logic;
        fir_en   : in  std_logic;
        addr_rd  : in  std_logic_vector(13 downto 0);
        data_rd  : out std_logic_vector(11 downto 0);
        full     : out std_logic
        -- Si tu Top_ADC real incluye mav_out, freq_hz y proc_done, mantenlos aqui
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

begin

    fir_clear <= not START;

    -- 1. Controlador SPI del Pmod AD1
    ADC_control : entity work.ADC_Controller
        port map (
            clk100   => clk100,
            nRST     => nRST,
            SDATA    => SDATA,
            START    => START,
            CS       => CS,
            DATA_OUT => data_adc,
            SCLK     => SCLK,
            DRDY     => drdy_int
        );

    -- 2. Filtro FIR paso bajo en hardware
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

    -- 3. Control de escritura en RAM
    ADC_write : entity work.WriteCtrl_ADC
        port map (
            clk100  => clk100,
            nRST    => nRST,
            DRDY    => drdy_mux,
            wr_en   => wr_en_int,
            addr_wr => addr_wr_int,
            full    => full
        );

    -- 4. Memoria RAM de 16384 muestras
    ADC_RAM : entity work.RAM1
        port map (
            clk100   => clk100,
            wr_en    => wr_en_int,
            addr_rd  => addr_rd,
            addr_wr  => addr_wr_int,
            data_in  => data_mux,
            data_out => data_rd
        );

end architecture Structural;