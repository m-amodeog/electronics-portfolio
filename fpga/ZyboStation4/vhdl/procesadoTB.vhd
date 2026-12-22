library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity procesadoTB is
end procesadoTB;

architecture Behavioral of procesadoTB is

    component Procesado_ADC is
        generic (
            N_SAMPLES : integer := 16384;
            SHIFT_MAV : integer := 14
        );
        port (
            clk100    : in  std_logic;
            nRST      : in  std_logic;
            START     : in  std_logic;
            DRDY      : in  std_logic;
            DATA_IN   : in  std_logic_vector(11 downto 0);
            mav_out   : out std_logic_vector(11 downto 0);
            freq_hz   : out std_logic_vector(19 downto 0);
            proc_done : out std_logic
        );
    end component;

    signal clk100    : std_logic := '0';
    signal nRST      : std_logic := '0';
    signal START     : std_logic := '0';
    signal DRDY      : std_logic := '0';
    signal DATA_IN   : std_logic_vector(11 downto 0) := std_logic_vector(to_unsigned(2048, 12));
    signal mav_out   : std_logic_vector(11 downto 0);
    signal freq_hz   : std_logic_vector(19 downto 0);
    signal proc_done : std_logic;
    signal sim_done  : boolean := false;

    constant clk_period : time := 10 ns; -- 100 MHz

begin

    UUT : Procesado_ADC
        generic map (
            N_SAMPLES => 16384,
            SHIFT_MAV => 14
        )
        port map (
            clk100    => clk100,
            nRST      => nRST,
            START     => START,
            DRDY      => DRDY,
            DATA_IN   => DATA_IN,
            mav_out   => mav_out,
            freq_hz   => freq_hz,
            proc_done => proc_done
        );

    -- Generacion de reloj de 100 MHz
    clk_process : process
    begin
        while not sim_done loop
            clk100 <= '0';
            wait for clk_period / 2;
            clk100 <= '1';
            wait for clk_period / 2;
        end loop;
        wait;
    end process;

    -- Estimulos para validar MAV y frecuencimetro (Hito 3)
    stim_proc : process
    begin
        -- Reset inicial
        nRST  <= '0';
        START <= '0';
        DRDY  <= '0';
        wait for 100 ns;
        nRST  <= '1';
        wait for 100 ns;

        -- PRUEBA 1: Onda cuadrada 100 Hz, amplitud pico 1500 (MAV esperado = 1500)
        -- A 100 kSPS (1 muestra cada 10 us = 1000 ciclos), 100 Hz son 1000 muestras/periodo
        START <= '1';
        for i in 0 to 16383 loop
            if (i mod 1000) < 500 then
                DATA_IN <= std_logic_vector(to_unsigned(3548, 12)); -- 2048 + 1500
            else
                DATA_IN <= std_logic_vector(to_unsigned(548, 12));  -- 2048 - 1500
            end if;

            wait for 999 * clk_period;
            DRDY <= '1';
            wait for clk_period;
            DRDY <= '0';
        end loop;

        wait until proc_done = '1';
        wait for 200 ns;

        assert to_integer(unsigned(mav_out)) = 1500
            report "Error Prueba 1: MAV esperado 1500" severity error;
        assert to_integer(unsigned(freq_hz)) = 100
            report "Error Prueba 1: Frecuencia esperada 100 Hz" severity error;

        -- Reinicio de captura bajando START
        START <= '0';
        wait for 200 ns;

        -- PRUEBA 2: Onda cuadrada 250 Hz, amplitud pico 1000 (MAV esperado = 1000)
        -- A 100 kSPS, 250 Hz son 400 muestras/periodo
        START <= '1';
        for i in 0 to 16383 loop
            if (i mod 400) < 200 then
                DATA_IN <= std_logic_vector(to_unsigned(3048, 12)); -- 2048 + 1000
            else
                DATA_IN <= std_logic_vector(to_unsigned(1048, 12)); -- 2048 - 1000
            end if;

            wait for 999 * clk_period;
            DRDY <= '1';
            wait for clk_period;
            DRDY <= '0';
        end loop;

        wait until proc_done = '1';
        wait for 200 ns;

        assert to_integer(unsigned(mav_out)) = 1000
            report "Error Prueba 2: MAV esperado 1000" severity error;
        assert to_integer(unsigned(freq_hz)) = 250
            report "Error Prueba 2: Frecuencia esperada 250 Hz" severity error;

        START    <= '0';
        wait for 100 ns;
        sim_done <= true;
        wait;
    end process;

end Behavioral;