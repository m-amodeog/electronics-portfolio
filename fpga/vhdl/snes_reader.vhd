library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity snes_reader is
    generic (
        CLK_FREQ_HZ : integer := 100_000_000 -- Reloj base PL (100 MHz)
    );
    port (
        clk         : in  std_logic;
        rst         : in  std_logic;
        snes_data   : in  std_logic;
        snes_latch  : out std_logic;
        snes_clock  : out std_logic;
        buttons     : out std_logic_vector(11 downto 0); -- Lógica positiva (1 = pulsado)
        data_valid  : out std_logic
    );
end snes_reader;

architecture Behavioral of snes_reader is

    -- Temporizaciones a 100 MHz:
    -- Semiperiodo de 6 us -> 600 ciclos
    constant HALF_PERIOD : integer := 600;
    -- Periodo de frame (60 Hz) -> ~1_666_667 ciclos
    constant FRAME_DELAY : integer := 1_666_667;

    type state_t is (IDLE, LATCH_HIGH, LATCH_LOW, SHIFT_LOW, SHIFT_HIGH, FINISH);
    signal state : state_t := IDLE;

    signal timer     : integer range 0 to FRAME_DELAY := 0;
    signal bit_idx   : integer range 0 to 15 := 0;
    signal shift_reg : std_logic_vector(15 downto 0) := (others => '1');

begin

    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '1' then
                state       <= IDLE;
                timer       <= 0;
                bit_idx     <= 0;
                snes_latch  <= '0';
                snes_clock  <= '1';
                data_valid  <= '0';
                buttons     <= (others => '0');
            else
                case state is
                    when IDLE =>
                        snes_clock <= '1';
                        snes_latch <= '0';
                        data_valid <= '0';
                        if timer >= FRAME_DELAY then
                            timer <= 0;
                            state <= LATCH_HIGH;
                        else
                            timer <= timer + 1;
                        end if;

                    when LATCH_HIGH =>
                        snes_latch <= '1';
                        if timer >= (2 * HALF_PERIOD) then -- 12 us
                            timer <= 0;
                            state <= LATCH_LOW;
                        else
                            timer <= timer + 1;
                        end if;

                    when LATCH_LOW =>
                        snes_latch <= '0';
                        if timer >= HALF_PERIOD then
                            timer     <= 0;
                            bit_idx   <= 0;
                            -- Primer bit (B) disponible inmediatamente
                            shift_reg(0) <= snes_data;
                            state     <= SHIFT_LOW;
                        else
                            timer <= timer + 1;
                        end if;

                    when SHIFT_LOW =>
                        snes_clock <= '0';
                        if timer >= HALF_PERIOD then
                            timer <= 0;
                            state <= SHIFT_HIGH;
                        else
                            timer <= timer + 1;
                        end if;

                    when SHIFT_HIGH =>
                        snes_clock <= '1';
                        if timer >= HALF_PERIOD then
                            timer <= 0;
                            bit_idx <= bit_idx + 1;
                            if bit_idx < 15 then
                                shift_reg(bit_idx + 1) <= snes_data;
                                state <= SHIFT_LOW;
                            else
                                state <= FINISH;
                            end if;
                        else
                            timer <= timer + 1;
                        end if;

                    when FINISH =>
                        -- Invertimos los 12 primeros bits (el mando usa logica negativa)
                        buttons    <= not shift_reg(11 downto 0);
                        data_valid <= '1';
                        timer      <= 0;
                        state      <= IDLE;
                end case;
            end if;
        end if;
    end process;

end Behavioral;