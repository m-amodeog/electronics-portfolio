library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_DAC_Controller is
end tb_DAC_Controller;

architecture behavior of tb_DAC_Controller is

    -- Declaracion de tu componente DAC exacto
    component DAC_Controller is
      port (
        clk100  : in  STD_LOGIC;
        nRST    : in  STD_LOGIC;
        SDATA   : in  STD_LOGIC_VECTOR ( 11 downto 0 );
        START   : in  STD_LOGIC;
        nSYNC   : out STD_LOGIC;
        D1      : out STD_LOGIC;
        CLK_OUT : out STD_LOGIC;
        DONE    : out STD_LOGIC
      );
    end component;

    -- Senales de estimulo (Entradas al DAC)
    signal CLK100  : std_logic := '0';
    signal nRST    : std_logic := '0';
    signal START   : std_logic := '0';
    signal SDATA   : std_logic_vector(11 downto 0) := (others => '0');

    -- Senales de monitorizacion (Salidas del DAC)
    signal CLK_OUT : std_logic;
    signal D1      : std_logic;
    signal DONE    : std_logic;
    signal nSYNC   : std_logic;

    -- Reloj de 100 MHz (10 ns)
    constant clk_period : time := 10 ns;

begin

    -- Instanciacion mapeando los puertos de DAC_Controller
    uut: DAC_Controller PORT MAP (
          clk100  => CLK100,
          nRST    => nRST,
          SDATA   => SDATA,
          START   => START,
          nSYNC   => nSYNC,
          D1      => D1,
          CLK_OUT => CLK_OUT,
          DONE    => DONE
        );

    -- Generacion del reloj base (100 MHz)
    clk_process : process
    begin
        CLK100 <= '0';
        wait for clk_period/2;
        CLK100 <= '1';
        wait for clk_period/2;
    end process;

    -- Proceso de estimulos
    stim_proc: process
    begin
        -- 1. Reset inicial
        nRST  <= '0';
        START <= '0';
        SDATA <= (others => '0');
        wait for 50 ns;

        -- Quitamos el reset
        nRST <= '1';
        wait for 50 ns;

        -- 2. Enviar el primer dato al DAC (ej. 0x8F5)
        SDATA <= x"8F5";
        START <= '1';
        wait for clk_period * 2;
        START <= '0';

        -- Esperar a que se complete la trama
        wait for 4 us;

        -- 3. Enviar un segundo dato (ej. 0xFFF - Maximo valor)
        SDATA <= x"FFF";
        START <= '1';
        wait for clk_period * 2;
        START <= '0';

        wait for 4 us;

        -- Fin de la simulacion
        assert false report "Simulacion del DAC terminada correctamente" severity failure;
    end process;

end behavior;