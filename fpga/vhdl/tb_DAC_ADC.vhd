library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.MATH_REAL.ALL;

entity tb_DAC_ADC_loopback is
end tb_DAC_ADC_loopback;

architecture Behavioral of tb_DAC_ADC_loopback is

    -- Constantes de reloj y simulacion
    constant CLK_PERIOD  : time    := 10 ns; -- 100 MHz
    constant N_SAMPLES   : integer := 16384;
    -- Numero de muestras a comprobar en lectura rapida (subir a 16384 para barrido completo)
    constant N_CHECK     : integer := 64;

    -- Reloj y resets
    signal clk100        : std_logic := '0';
    signal nRST_dac      : std_logic := '0';
    signal nRST_adc      : std_logic := '0';

    -- Interfaz simulada tipo AXI hacia la RAM del DAC (emula Vitis)
    signal dac_wr_en     : std_logic := '0';
    signal dac_addr_wr   : std_logic_vector(13 downto 0) := (others => '0');
    signal dac_data_in   : std_logic_vector(11 downto 0) := (others => '0');
    signal dac_start_ext : std_logic := '0';

    -- Cables internos cadena DAC (RAM1 + AddrCtrl + DAC_Controller)
    signal dac_addr_rd   : std_logic_vector(13 downto 0);
    signal dac_data_rd   : std_logic_vector(11 downto 0);
    signal dac_done      : std_logic;
    signal dac_start_ac  : std_logic;
    signal dac_start_or  : std_logic;

    -- Pines fisicos del Pmod DA2 (salida del DAC)
    signal nSYNC_dac     : std_logic;
    signal D1_dac        : std_logic;
    signal CLK_OUT_dac   : std_logic;

    -- "Cable analogico" virtual entre Pmod DA2 y Pmod AD1
    signal v_analog_bus  : std_logic_vector(11 downto 0) := x"800"; -- 2048 (1.65V)
    signal v_analog_v    : real := 1.65;

    -- Pines fisicos del Pmod AD1 (entrada/control del ADC)
    signal SDATA_adc     : std_logic := '0';
    signal CS_adc        : std_logic;
    signal SCLK_adc      : std_logic;

    -- Interfaz simulada tipo AXI hacia Top_ADC (emula Vitis)
    signal adc_start     : std_logic := '0';
    signal adc_addr_rd   : std_logic_vector(13 downto 0) := (others => '0');
    signal adc_data_rd   : std_logic_vector(11 downto 0);
    signal adc_full      : std_logic;

    -- Registros internos de los modelos comportamentales DA2 y AD1
    signal da2_shift_reg : std_logic_vector(15 downto 0) := (others => '0');
    signal ad1_tx_reg    : std_logic_vector(15 downto 0) := (others => '0');

begin

    --------------------------------------------------------------------
    -- 1. GENERADOR DE RELOJ (100 MHz)
    --------------------------------------------------------------------
    clk100 <= not clk100 after CLK_PERIOD / 2;

    --------------------------------------------------------------------
    -- 2. INSTANCIACION CADENA DAC (RAM1 + AddrCtrl + DAC_Controller)
    --------------------------------------------------------------------
    U_DAC_RAM : entity work.RAM1
        generic map (
            d_width    => 12,
            addr_width => 14
        )
        port map (
            clk100   => clk100,
            wr_en    => dac_wr_en,
            addr_wr  => dac_addr_wr,
            addr_rd  => dac_addr_rd,
            data_in  => dac_data_in,
            data_out => dac_data_rd
        );

    U_DAC_ADDR : entity work.AddrCtrl
        port map (
            clk100  => clk100,
            nRST    => nRST_dac,
            DONE    => dac_done,
            START   => dac_start_ac,
            addr_rd => dac_addr_rd
        );

    dac_start_or <= dac_start_ext or dac_start_ac;

    U_DAC_CTRL : entity work.DAC_Controller
        port map (
            clk100  => clk100,
            nRST    => nRST_dac,
            SDATA   => dac_data_rd,
            START   => dac_start_or,
            nSYNC   => nSYNC_dac,
            D1      => D1_dac,
            CLK_OUT => CLK_OUT_dac,
            DONE    => dac_done
        );

    --------------------------------------------------------------------
    -- 3. MODELO COMPORTAMENTAL DEL PMOD DA2 (DAC121S101)
    --    Deserializa D1 y actualiza el "voltaje analogico"
    --------------------------------------------------------------------
    p_modelo_da2 : process(CLK_OUT_dac, nSYNC_dac)
    begin
        if falling_edge(CLK_OUT_dac) then
            if nSYNC_dac = '0' then
                da2_shift_reg <= da2_shift_reg(14 downto 0) & D1_dac;
            end if;
        end if;

        if rising_edge(nSYNC_dac) then
            v_analog_bus <= da2_shift_reg(11 downto 0);
            v_analog_v   <= (real(to_integer(unsigned(da2_shift_reg(11 downto 0)))) * 3.3) / 4095.0;
        end if;
    end process;

    --------------------------------------------------------------------
    -- 4. MODELO COMPORTAMENTAL DEL PMOD AD1 (AD7476A)
    --    Muestrea v_analog_bus al bajar CS y saca bits serie por SDATA
    --------------------------------------------------------------------
    p_modelo_ad1 : process(CS_adc, SCLK_adc)
    begin
        if falling_edge(CS_adc) then
            -- Trama AD7476A: 4 ceros de cabecera + 12 bits de dato
            ad1_tx_reg <= "0000" & v_analog_bus;
        elsif falling_edge(SCLK_adc) then
            if CS_adc = '0' then
                ad1_tx_reg <= ad1_tx_reg(14 downto 0) & '0';
            end if;
        end if;
    end process;

    SDATA_adc <= ad1_tx_reg(15) when CS_adc = '0' else '0';

    --------------------------------------------------------------------
    -- 5. INSTANCIACION DEL TOP_ADC
    --------------------------------------------------------------------
    U_TOP_ADC : entity work.Top_ADC
        port map (
            clk100  => clk100,
            nRST    => nRST_adc,
            SDATA   => SDATA_adc,
            CS      => CS_adc,
            SCLK    => SCLK_adc,
            START   => adc_start,
            addr_rd => adc_addr_rd,
            data_rd => adc_data_rd,
            full    => adc_full
        );

    --------------------------------------------------------------------
    -- 6. PROCESO DE ESTIMULOS (Emula las acciones de Vitis)
    --------------------------------------------------------------------
    p_stim : process
        variable muestra_int : integer;
        variable fase_rad    : real;
    begin
        -- Mantenemos DAC y ADC en reset mientras cargamos la RAM1 (RAM1 no tiene reset)
        nRST_dac      <= '0';
        nRST_adc      <= '0';
        dac_wr_en     <= '0';
        dac_start_ext <= '0';
        adc_start     <= '0';
        wait for 50 ns;

        -- A) CARGA DE ONDA EN RAM DEL DAC (equivalente a aplicar_parametros_dac)
        report "[TB] Cargando 16384 muestras senoidales en RAM del DAC..." severity note;
        for i in 0 to N_SAMPLES - 1 loop
            fase_rad    := (2.0 * MATH_PI * 64.0 * real(i)) / real(N_SAMPLES);
            muestra_int := integer(2048.0 + 2047.0 * sin(fase_rad));

            dac_addr_wr <= std_logic_vector(to_unsigned(i, 14));
            dac_data_in <= std_logic_vector(to_unsigned(muestra_int, 12));
            dac_wr_en   <= '1';
            wait until rising_edge(clk100);
        end loop;
        dac_wr_en <= '0';
        wait until rising_edge(clk100);

        -- B) ARRANCAR EL DAC
        report "[TB] Arrancando emision continua del DAC..." severity note;
        nRST_dac <= '1';
        wait for 30 ns;
        dac_start_ext <= '1';
        wait for 100 ns;
        dac_start_ext <= '0';

        -- Dejamos que el DAC emita un par de tramas para estabilizar v_analog_bus
        wait for 5 us;

        -- C) ARRANCAR CAPTURA DEL ADC (equivalente a leer_medidas_adc)
        report "[TB] Iniciando captura en Top_ADC..." severity note;
        nRST_adc  <= '1';
        wait for 30 ns;
        adc_start <= '1';

        -- OPCION 1 (Rapida para depurar): esperar 150 us y leer las primeras N_CHECK muestras
        -- OPCION 2 (Completa): descomentar la linea de wait until adc_full = '1' (tarda ~17 ms sim)
        wait for 150 us;
        -- wait until adc_full = '1';

        adc_start <= '0';
        wait for 100 ns;

        -- D) LEER MUESTRAS CAPTURADAS DESDE LA RAM DEL ADC
        report "[TB] Leyendo muestras almacenadas en RAM del ADC..." severity note;
        for i in 0 to N_CHECK - 1 loop
            adc_addr_rd <= std_logic_vector(to_unsigned(i, 14));
            wait until rising_edge(clk100);
            wait until rising_edge(clk100); -- 1 ciclo extra por lectura sincrona de RAM1
            report "ADC_RAM[" & integer'image(i) & "] = " &
                   integer'image(to_integer(unsigned(adc_data_rd))) severity note;
        end loop;

        report "[TB] Simulacion DAC-ADC finalizada correctamente." severity note;
        wait;
    end process;

end Behavioral;