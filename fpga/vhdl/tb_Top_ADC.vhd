library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_Top_ADC is
end tb_Top_ADC;

architecture Behavioral of tb_Top_ADC is

    -- Senales de conexion con Top_ADC
    signal clk100  : std_logic := '0';
    signal nRST    : std_logic := '0';
    signal SDATA   : std_logic := '0';
    signal CS      : std_logic;
    signal SCLK    : std_logic;
    signal START   : std_logic := '0';
    signal addr_rd : std_logic_vector(13 downto 0) := (others => '0');
    signal data_rd : std_logic_vector(11 downto 0);
    signal full    : std_logic;

    constant CLK_PERIOD : time := 10 ns; -- 100 MHz

begin

    -- Instancia del modulo completo (DUT)
    DUT : entity work.Top_ADC
        port map (
            clk100  => clk100,
            nRST    => nRST,
            SDATA   => SDATA,
            CS      => CS,
            SCLK    => SCLK,
            START   => START,
            addr_rd => addr_rd,
            data_rd => data_rd,
            full    => full
        );

    -- Generacion del reloj de 100 MHz
    p_clk : process
    begin
        clk100 <= '0';
        wait for CLK_PERIOD / 2;
        clk100 <= '1';
        wait for CLK_PERIOD / 2;
    end process;

    -- Modelo del Pmod AD1: envia 4 ceros + 12 bits por SDATA
    p_pmod_ad1 : process
        variable muestra_12b : std_logic_vector(11 downto 0);
        variable trama_16b   : std_logic_vector(15 downto 0);
        variable num_muestra : integer := 0;
    begin
        SDATA <= '0';
        loop
            -- Espera a que el controlador baje CS
            wait until falling_edge(CS);

            -- Primeras 4 muestras fijas conocidas y el resto rampa incremental
            case num_muestra is
                when 0      => muestra_12b := x"A55";
                when 1      => muestra_12b := x"123";
                when 2      => muestra_12b := x"FFF";
                when 3      => muestra_12b := x"5AA";
                when others => muestra_12b := std_logic_vector(to_unsigned((num_muestra + 16) mod 4096, 12));
            end case;

            -- Trama de 16 bits: 4 ceros de cabecera + 12 bits de dato (MSB primero)
            trama_16b := "0000" & muestra_12b;

            -- Coloca el primer bit (bit 15) al bajar CS
            SDATA <= trama_16b(15);

            -- Coloca los 15 bits siguientes en cada flanco de bajada de SCLK
            for i in 14 downto 0 loop
                wait until falling_edge(SCLK);
                SDATA <= trama_16b(i);
            end loop;

            -- Espera el fin de la conversion para preparar la siguiente muestra
            wait until rising_edge(CS);
            num_muestra := num_muestra + 1;
        end loop;
    end process;

    -- Proceso principal de estimulos y verificacion de lectura en RAM
    p_stim : process
    begin
        -- 1. Reset inicial
        nRST  <= '0';
        START <= '0';
        wait for 50 ns;
        nRST  <= '1';
        wait for 30 ns;

        -- 2. Arranca adquisicion continua hasta llenar las 16384 posiciones
        START <= '1';
        wait until full = '1';
        wait for 200 ns;
        START <= '0';

        -- 3. Lectura de comprobacion desde la RAM (puerto addr_rd / data_rd)
        addr_rd <= std_logic_vector(to_unsigned(0, 14));
        wait for 30 ns;
        assert data_rd = x"A55" report "Error en direccion 0" severity error;

        addr_rd <= std_logic_vector(to_unsigned(1, 14));
        wait for 30 ns;
        assert data_rd = x"123" report "Error en direccion 1" severity error;

        addr_rd <= std_logic_vector(to_unsigned(2, 14));
        wait for 30 ns;
        assert data_rd = x"FFF" report "Error en direccion 2" severity error;

        addr_rd <= std_logic_vector(to_unsigned(3, 14));
        wait for 30 ns;
        assert data_rd = x"5AA" report "Error en direccion 3" severity error;

        addr_rd <= std_logic_vector(to_unsigned(4, 14));
        wait for 30 ns;
        assert data_rd = x"014" report "Error en direccion 4" severity error;

        addr_rd <= std_logic_vector(to_unsigned(16383, 14));
        wait for 30 ns;
        assert data_rd = x"00F" report "Error en direccion 16383" severity error;

        report "Simulacion completada correctamente" severity note;
        wait;
    end process;

end Behavioral;