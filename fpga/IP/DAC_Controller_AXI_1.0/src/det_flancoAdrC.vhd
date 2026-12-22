library IEEE;
use IEEE.STD_LOGIC_1164.ALL;


  entity det_flancoAdrC is
      Port (
          clk100 : in  STD_LOGIC; -- Reloj maestro
          nRST : in  STD_LOGIC; -- Reset asíncrono
          DONE : in  STD_LOGIC; -- Entrada física ruidosa o asíncrona (botón)
          enCnt : out STD_LOGIC  -- Pulso limpio de un solo ciclo de duración
      );
  end det_flancoAdrC;

  architecture Behavioral of det_flancoAdrC is
      signal q1 : STD_LOGIC := '0'; -- Primera etapa del muestreo
      signal q2 : STD_LOGIC := '0'; -- Segunda etapa (estado anterior)
  begin
    process(clk100, nRST)
      begin
          if nRST = '0' then
              q1 <= '0';
              q2 <= '0';
          elsif rising_edge(clk100) then
              q1 <= DONE;
              q2 <= q1;
          end if;
      end process;

      -- Sentencia concurrente: lógica combinacional para detectar el flanco (estado actual alto y anterior bajo)
      enCnt <= q1 and (not q2);

  end Behavioral;
