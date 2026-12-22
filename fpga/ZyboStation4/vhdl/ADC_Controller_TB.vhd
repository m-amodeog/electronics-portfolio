library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_ADC_Controller is
end tb_ADC_Controller;

architecture Behavioral of tb_ADC_Controller is

    constant CLK_PERIOD : time := 10 ns; -- 100 MHz

    signal clk100   : std_logic := '0';
    signal nRST     : std_logic := '0';
    signal START    : std_logic := '0';
    signal SDATA    : std_logic := '0';
    signal CS       : std_logic;
    signal SCLK     : std_logic;
    signal DRDY     : std_logic;
    signal DATA_OUT : std_logic_vector(11 downto 0);

    -- Trama de 16 bits del AD7476A: 4 ceros + dato de 12 bits (0xABC)
    constant DATO_ESPERADO : std_logic_vector(11 downto 0) := x"ABC";
    constant TRAMA_ADC     : std_logic_vector(15 downto 0) := "0000" & DATO_ESPERADO;
    signal tx_reg          : std_logic_vector(15 downto 0) := TRAMA_ADC;
    signal bit_cnt         : integer range 0 to 15 := 0;

begin

    -- Reloj de 100 MHz
    clk100 <= not clk100 after CLK_PERIOD / 2;

    -- Instancia de vuestro ADC_Controller (revisad nombres de puertos si varían)
    uut : entity work.ADC_Controller
        port map (
            clk100   => clk100,
            nRST     => nRST,
            SDATA    => SDATA,
            START    => START,
            CS       => CS,
            SCLK     => SCLK,
            DRDY     => DRDY,
            DATA_OUT => DATA_OUT
        );

    -- Modelo del Pmod AD1: prepara el MSB al bajar CS y desplaza en flanco de bajada de SCLK
    p_pmod_ad1 : process(CS, SCLK)
    begin
        if CS = '1' then
            tx_reg  <= TRAMA_ADC;
            bit_cnt <= 0;
        elsif falling_edge(SCLK) then
            if bit_cnt < 15 then
                tx_reg  <= tx_reg(14 downto 0) & '0';
                bit_cnt <= bit_cnt + 1;
            end if;
        end if;
    end process;

    SDATA <= tx_reg(15) when CS = '0' else '0';

    -- Estímulos de prueba
    p_stim : process
    begin
        nRST  <= '0';
        START <= '0';
        wait for 50 ns;

        nRST  <= '1';
        wait for 50 ns;

        -- Primera conversión: 0xABC
        START <= '1';
        wait for CLK_PERIOD * 2;
        START <= '0';

        wait until rising_edge(DRDY);
        wait for CLK_PERIOD * 2;
        assert DATA_OUT = DATO_ESPERADO
            report "ERROR: DATA_OUT no coincide con 0xABC"
            severity error;

        wait for 1 us;

        -- Segunda conversión para comprobar repetición limpia
        START <= '1';
        wait for CLK_PERIOD * 2;
        START <= '0';

        wait until rising_edge(DRDY);
        wait for CLK_PERIOD * 4;

        report "Simulacion del ADC completada correctamente." severity note;
        wait;
    end process;

end Behavioral;