----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    10/12/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    fir_paso_bajo - Behavioral
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Filtro digital FIR paso bajo de 63 taps (ventana Hamming, fc = 5 kHz,
--   fs = 99.15 kHz) con coeficientes en formato Q1.15, centrado de muestra en
--   2048, redondeo, restauracion de offset y saturacion a 12 bits sin signo.
--
-- Dependencies:
--   Ninguna
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity fir_paso_bajo is
    port (
        clk100    : in  std_logic;
        nRST      : in  std_logic;
        clear     : in  std_logic; -- '1' cuando START = '0' para limpiar el buffer
        drdy_in   : in  std_logic;
        data_in   : in  std_logic_vector(11 downto 0);
        valid_out : out std_logic;
        data_out  : out std_logic_vector(11 downto 0)
    );
end entity fir_paso_bajo;

architecture Behavioral of fir_paso_bajo is

    constant FIR_N : integer := 63;

    type coeff_array_t is array (0 to FIR_N - 1) of signed(15 downto 0);
    type sample_buf_t  is array (0 to FIR_N - 1) of signed(15 downto 0);

    -- Coeficientes FIR paso bajo (N=63, Hamming, fc=5 kHz, fs=99.15 kHz) en Q1.15
    constant H_COEFF : coeff_array_t := (
        to_signed(  -10, 16), to_signed(   -2, 16), to_signed(    7, 16), to_signed(   20, 16),
        to_signed(   35, 16), to_signed(   51, 16), to_signed(   67, 16), to_signed(   80, 16),
        to_signed(   85, 16), to_signed(   78, 16), to_signed(   53, 16), to_signed(    9, 16),
        to_signed(  -54, 16), to_signed( -135, 16), to_signed( -225, 16), to_signed( -315, 16),
        to_signed( -391, 16), to_signed( -436, 16), to_signed( -435, 16), to_signed( -373, 16),
        to_signed( -237, 16), to_signed(  -22, 16), to_signed(  272, 16), to_signed(  636, 16),
        to_signed( 1055, 16), to_signed( 1507, 16), to_signed( 1963, 16), to_signed( 2392, 16),
        to_signed( 2766, 16), to_signed( 3055, 16), to_signed( 3238, 16), to_signed( 3300, 16),
        to_signed( 3238, 16), to_signed( 3055, 16), to_signed( 2766, 16), to_signed( 2392, 16),
        to_signed( 1963, 16), to_signed( 1507, 16), to_signed( 1055, 16), to_signed(  636, 16),
        to_signed(  272, 16), to_signed(  -22, 16), to_signed( -237, 16), to_signed( -373, 16),
        to_signed( -435, 16), to_signed( -436, 16), to_signed( -391, 16), to_signed( -315, 16),
        to_signed( -225, 16), to_signed( -135, 16), to_signed(  -54, 16), to_signed(    9, 16),
        to_signed(   53, 16), to_signed(   78, 16), to_signed(   85, 16), to_signed(   80, 16),
        to_signed(   67, 16), to_signed(   51, 16), to_signed(   35, 16), to_signed(   20, 16),
        to_signed(    7, 16), to_signed(   -2, 16), to_signed(  -10, 16)
    );

    type state_t is (IDLE, CALC, DONE);
    signal state     : state_t := IDLE;

    signal x_buf     : sample_buf_t := (others => (others => '0'));
    signal wr_ptr    : integer range 0 to FIR_N - 1 := 0;
    signal rd_ptr    : integer range 0 to FIR_N - 1 := 0;
    signal tap_idx   : integer range 0 to FIR_N - 1 := 0;
    signal acc       : signed(39 downto 0) := (others => '0');
    signal drdy_prev : std_logic := '0';

begin

    process(clk100)
        variable x_centrado : signed(15 downto 0);
        variable prod       : signed(31 downto 0);
        variable y_round    : signed(39 downto 0);
        variable y_offset   : signed(39 downto 0);
    begin
        if rising_edge(clk100) then
            if nRST = '0' or clear = '1' then
                state     <= IDLE;
                x_buf     <= (others => (others => '0'));
                wr_ptr    <= 0;
                rd_ptr    <= 0;
                tap_idx   <= 0;
                acc       <= (others => '0');
                drdy_prev <= '0';
                valid_out <= '0';
                data_out  <= std_logic_vector(to_unsigned(2048, 12));
            else
                drdy_prev <= drdy_in;
                valid_out <= '0';

                case state is
                    when IDLE =>
                        -- Flanco de subida en drdy_in
                        if drdy_in = '1' and drdy_prev = '0' then
                            x_centrado    := signed("0000" & data_in) - to_signed(2048, 16);
                            x_buf(wr_ptr) <= x_centrado;
                            rd_ptr        <= wr_ptr;
                            tap_idx       <= 0;
                            acc           <= (others => '0');

                            if wr_ptr = FIR_N - 1 then
                                wr_ptr <= 0;
                            else
                                wr_ptr <= wr_ptr + 1;
                            end if;

                            state <= CALC;
                        end if;

                    when CALC =>
                        prod := x_buf(rd_ptr) * H_COEFF(tap_idx);
                        acc  <= acc + resize(prod, 40);

                        if rd_ptr = 0 then
                            rd_ptr <= FIR_N - 1;
                        else
                            rd_ptr <= rd_ptr - 1;
                        end if;

                        if tap_idx = FIR_N - 1 then
                            state <= DONE;
                        else
                            tap_idx <= tap_idx + 1;
                        end if;

                    when DONE =>
                        -- Redondeo y desplazamiento de Q1.15 a entero, mas offset 2048
                        y_round  := shift_right(acc + to_signed(16384, 40), 15);
                        y_offset := y_round + to_signed(2048, 40);

                        -- Saturacion a 12 bits sin signo (0..4095)
                        if y_offset < to_signed(0, 40) then
                            data_out <= (others => '0');
                        elsif y_offset > to_signed(4095, 40) then
                            data_out <= (others => '1');
                        else
                            data_out <= std_logic_vector(y_offset(11 downto 0));
                        end if;

                        valid_out <= '1';
                        state     <= IDLE;
                end case;
            end if;
        end if;
    end process;

end architecture Behavioral;