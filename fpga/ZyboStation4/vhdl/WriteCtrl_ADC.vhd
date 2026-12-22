library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.numeric_std.all;

entity WriteCtrl_ADC is
    port (
        clk100   : in  std_logic;
        nRST     : in  std_logic;
        DRDY     : in  std_logic;
        wr_en    : out std_logic;
        addr_wr  : out std_logic_vector(13 downto 0);
        full  : out std_logic 
    );
end WriteCtrl_ADC;

architecture Behavioral of WriteCtrl_ADC is
    signal contador : unsigned(13 downto 0) := (others => '0');
    signal lleno    : std_logic := '0';
begin

    process(clk100, nRST)
    begin
        if nRST = '0' then
            contador <= (others => '0');
            lleno    <= '0';
        elsif rising_edge(clk100) then
            if DRDY = '1' and lleno = '0' then
                if contador = to_unsigned(16383, 14) then
                    lleno <= '1'; -- Ya se ha escrito la ultima direccion (16383)
                else
                    contador <= contador + 1;
                end if;
            end if;
        end if;
    end process;

    -- Escribe en RAM cuando llega un dato y la memoria aun no esta llena
    wr_en   <= '1' when (DRDY = '1' and lleno = '0') else '0';
    addr_wr <= std_logic_vector(contador);
    full <= lleno;

end Behavioral;