library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity Prescaler is
    Port(
        clk100 : in STD_LOGIC;
        nRST   : in STD_LOGIC;
        clkDiv : out STD_LOGIC
    );
end Prescaler;

architecture Behavioral of Prescaler is

    constant C_FIN_CUENTA : integer := 4 - 1; 
    
    signal contador : integer range 0 to C_FIN_CUENTA := 0;
    signal q_ant : STD_LOGIC := '0'; -- Registro interno que almacena el estado actual

begin

    process(clk100, nRST)
    begin
        if nRST = '0' then
            contador <= 0;
            q_ant    <= '0';     
            elsif rising_edge(clk100) then
                if contador = C_FIN_CUENTA then
                    contador <= 0;
                    q_ant <= not q_ant; -- Cambia el estado del registro interno
                else
                    contador <= contador + 1;
                end if;   
        end if;
    end process;
    
    clkDiv <= q_ant;

end Behavioral;
