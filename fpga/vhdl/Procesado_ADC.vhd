----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    03/12/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    Procesado_ADC - Behavioral
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Bloque de procesado de senal para el ADC sobre ventana de N_SAMPLES (16384):
--   calcula el valor absoluto medio (MAV) y la frecuencia de senal mediante
--   deteccion de cruces con histeresis y division entera secuencial de 40 bits.
--
-- Dependencies:
--   Ninguna
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity Procesado_ADC is
    generic (
        N_SAMPLES : integer := 16384; -- Potencia de 2 (2^14)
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
end Procesado_ADC;

architecture Behavioral of Procesado_ADC is
    type state_t is (CAPTURING, DIVIDING, DONE_ST);
    signal state : state_t := CAPTURING;

    constant MID_VAL     : signed(12 downto 0)   := to_signed(2048, 13);
    constant UMBRAL_ALTO : unsigned(11 downto 0) := to_unsigned(2090, 12); -- 2048 + 42
    constant UMBRAL_BAJO : unsigned(11 downto 0) := to_unsigned(2006, 12); -- 2048 - 42
    constant CLK_FREQ    : unsigned(39 downto 0) := to_unsigned(100000000, 40);

    signal cnt_muestras   : integer range 0 to N_SAMPLES := 0;
    signal suma_abs       : unsigned(26 downto 0) := (others => '0');
    signal clk_cnt        : unsigned(39 downto 0) := (others => '0');
    signal estado_alto    : std_logic := '0';
    signal cruces         : unsigned(15 downto 0) := (others => '0');
    signal t_primer_cruce : unsigned(39 downto 0) := (others => '0');
    signal t_ultimo_cruce : unsigned(39 downto 0) := (others => '0');

    -- Senales para division entera secuencial de 40 bits
    signal div_cnt       : integer range 0 to 40 := 0;
    signal dividendo     : unsigned(39 downto 0) := (others => '0');
    signal divisor       : unsigned(39 downto 0) := (others => '0');
    signal cociente      : unsigned(39 downto 0) := (others => '0');
    signal resto         : unsigned(39 downto 0) := (others => '0');

    signal mav_reg       : std_logic_vector(11 downto 0) := (others => '0');
    signal freq_reg      : std_logic_vector(19 downto 0) := (others => '0');
    signal done_reg      : std_logic := '0';
begin

    process(clk100, nRST)
        variable diff          : signed(12 downto 0);
        variable abs_val       : unsigned(12 downto 0);
        variable next_suma     : unsigned(26 downto 0);
        variable next_cruces   : unsigned(15 downto 0);
        variable next_t_ultimo : unsigned(39 downto 0);
        variable delta_t       : unsigned(39 downto 0);
        variable resto_shift   : unsigned(39 downto 0);
    begin
        if nRST = '0' then
            state          <= CAPTURING;
            cnt_muestras   <= 0;
            suma_abs       <= (others => '0');
            clk_cnt        <= (others => '0');
            estado_alto    <= '0';
            cruces         <= (others => '0');
            t_primer_cruce <= (others => '0');
            t_ultimo_cruce <= (others => '0');
            mav_reg        <= (others => '0');
            freq_reg       <= (others => '0');
            done_reg       <= '0';
        elsif rising_edge(clk100) then
            if START = '0' then
                state          <= CAPTURING;
                cnt_muestras   <= 0;
                suma_abs       <= (others => '0');
                clk_cnt        <= (others => '0');
                estado_alto    <= '0';
                cruces         <= (others => '0');
                t_primer_cruce <= (others => '0');
                t_ultimo_cruce <= (others => '0');
                done_reg       <= '0';
            else
                case state is
                    when CAPTURING =>
                        clk_cnt <= clk_cnt + 1;

                        if DRDY = '1' then
                            -- 1. Acumulacion para MAV
                            diff      := signed('0' & DATA_IN) - MID_VAL;
                            abs_val   := unsigned(abs(diff));
                            next_suma := suma_abs + resize(abs_val, 27);
                            suma_abs  <= next_suma;

                            -- 2. Deteccion de flancos ascendentes con histeresis
                            next_cruces   := cruces;
                            next_t_ultimo := t_ultimo_cruce;

                            if cnt_muestras = 0 then
                                if unsigned(DATA_IN) >= to_unsigned(2048, 12) then
                                    estado_alto <= '1';
                                else
                                    estado_alto <= '0';
                                end if;
                            else
                                if estado_alto = '0' and unsigned(DATA_IN) > UMBRAL_ALTO then
                                    estado_alto <= '1';
                                    if cruces = 0 then
                                        t_primer_cruce <= clk_cnt;
                                    end if;
                                    next_t_ultimo  := clk_cnt;
                                    t_ultimo_cruce <= clk_cnt;
                                    next_cruces    := cruces + 1;
                                    cruces         <= next_cruces;
                                elsif estado_alto = '1' and unsigned(DATA_IN) < UMBRAL_BAJO then
                                    estado_alto <= '0';
                                end if;
                            end if;

                            -- 3. Fin de ventana de N_SAMPLES muestras
                            if cnt_muestras = N_SAMPLES - 1 then
                                mav_reg <= std_logic_vector(next_suma(SHIFT_MAV + 11 downto SHIFT_MAV));

                                if next_suma(SHIFT_MAV + 11 downto SHIFT_MAV) >= to_unsigned(25, 12)
                                   and next_cruces > 1 and next_t_ultimo > t_primer_cruce then
                                    delta_t   := next_t_ultimo - t_primer_cruce;
                                    dividendo <= resize((next_cruces - 1) * CLK_FREQ, 40);
                                    divisor   <= delta_t;
                                    cociente  <= (others => '0');
                                    resto     <= (others => '0');
                                    div_cnt   <= 0;
                                    state     <= DIVIDING;
                                else
                                    freq_reg <= (others => '0');
                                    done_reg <= '1';
                                    state    <= DONE_ST;
                                end if;
                            else
                                cnt_muestras <= cnt_muestras + 1;
                            end if;
                        end if;

                    when DIVIDING =>
                        resto_shift := resto(38 downto 0) & dividendo(39);
                        dividendo   <= dividendo(38 downto 0) & '0';
                        if resto_shift >= divisor then
                            resto    <= resto_shift - divisor;
                            cociente <= cociente(38 downto 0) & '1';
                        else
                            resto    <= resto_shift;
                            cociente <= cociente(38 downto 0) & '0';
                        end if;

                        if div_cnt = 39 then
                            if resto_shift >= divisor then
                                freq_reg <= std_logic_vector(cociente(18 downto 0) & '1');
                            else
                                freq_reg <= std_logic_vector(cociente(18 downto 0) & '0');
                            end if;
                            done_reg <= '1';
                            state    <= DONE_ST;
                        else
                            div_cnt <= div_cnt + 1;
                        end if;

                    when DONE_ST =>
                        done_reg <= '1';
                end case;
            end if;
        end if;
    end process;

    mav_out   <= mav_reg;
    freq_hz   <= freq_reg;
    proc_done <= done_reg;

end Behavioral;