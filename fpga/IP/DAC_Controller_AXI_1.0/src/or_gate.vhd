----------------------------------------------------------------------------------
-- Modulo: or_gate
-- Descripcion: Puerta logica OR basica de dos entradas
----------------------------------------------------------------------------------

-- Inclusion de la libreria estandar IEEE
library IEEE;
-- Paquete basico para manejar senales logicas estandar (std_logic)
use IEEE.STD_LOGIC_1164.ALL;

-- Declaracion de la entidad: define las entradas y salidas externas del circuito
entity or_gate is
    Port ( 
        A : in  STD_LOGIC;  -- Primera entrada de la puerta logica
        B : in  STD_LOGIC;  -- Segunda entrada de la puerta logica
        C : out STD_LOGIC   -- Salida con el resultado de la operacion
    );
end or_gate;

-- Descripcion del comportamiento interno del circuito
architecture Behavioral of or_gate is

begin

    -- Asignacion concurrente: realiza la operacion logica OR entre A y B
    -- La salida C vale '1' si al menos una de las entradas esta a '1'
    C <= A or B;
    
end Behavioral;