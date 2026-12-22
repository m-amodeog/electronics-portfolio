
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;



entity ShiftRegister is
    Port ( DATA1     : in std_logic_vector(11 downto 0);
           LoadData  : in STD_LOGIC;
           enShift   : in STD_LOGIC;
           clkDiv    : in STD_LOGIC;
           D1        : out STD_LOGIC
        
           );
end ShiftRegister;

architecture Behavioral of ShiftRegister is
    signal reg : std_logic_vector(15 downto 0) := (others => '0');
begin

    p_shift: process(clkDiv)
    begin
        if rising_edge(clkDiv) then
            if LoadData = '1' then
                reg <= "0000" & DATA1;
            elsif enShift = '1' then
                reg <= reg(14 downto 0) & '0';
            end if;
        end if;
    end process;

    -- El bit más significativo sale de forma continua por D1
    D1 <= reg(15);

end Behavioral;
