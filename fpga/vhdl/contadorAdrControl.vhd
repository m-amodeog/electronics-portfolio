library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.numeric_std.all;

entity contadorAdrControl is
    port (
        clk100   : in  std_logic;
        nRST     : in  std_logic;
        enCnt    : in  std_logic;
        addr_rd  : out std_logic_vector(13 downto 0)
    );
end contadorAdrControl;

architecture Behavioral of contadorAdrControl is
    signal contador : unsigned(13 downto 0) := (others => '0');
begin

    process(clk100, nRST)
    begin
        if nRST = '0' then
            contador <= (others => '0');
        elsif rising_edge(clk100) then
            if enCnt = '1' then
                if contador = to_unsigned(16383, 14) then  -- 2^14 - 1
                    contador <= (others => '0');
                else
                    contador <= contador + 1;
                end if;
            end if; 
        end if;
    end process;

    addr_rd <= std_logic_vector(contador);
  end Behavioral;  
