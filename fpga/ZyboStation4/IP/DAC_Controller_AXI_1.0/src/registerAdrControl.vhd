library IEEE;
use IEEE.STD_LOGIC_1164.ALL;


entity registerAdrControl is
    Port ( clk100     : in std_logic;
           nRST       : in STD_LOGIC;
           enCnt      : in STD_LOGIC;
           START      : out STD_LOGIC
         );
end registerAdrControl;

architecture Behavioral of registerAdrControl is
begin
  process(clk100, nRST)
  begin
    if nRST = '0' then
        START <= '0';
      elsif rising_edge(clk100) then
      START <= enCnt;
    end if;
  end process;

end Behavioral;
