library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity AddrCtrl is
    port (
        clk100  : in  std_logic;
        nRST    : in  std_logic;
        DONE    : in  std_logic;
        START   : out std_logic;
        addr_rd : out std_logic_vector(13 downto 0)
    );
end AddrCtrl;

architecture Structural of AddrCtrl is
    signal enCnt : std_logic;
begin
    Addr_det : entity work.det_flancoAdrC
        port map (clk100 => clk100, nRST => nRST, DONE => DONE, enCnt => enCnt);

    Addr_cnt : entity work.contadorAdrControl
        port map (clk100 => clk100, nRST => nRST, enCnt => enCnt, addr_rd => addr_rd);

    Addr_reg : entity work.registerAdrControl
        port map (clk100 => clk100, nRST => nRST, enCnt => enCnt, START => START);
end Structural;