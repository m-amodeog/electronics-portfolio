----------------------------------------------------------------------------------
-- Company:        Universidad Rey Juan Carlos
-- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
--
-- Create Date:    27/11/2026
-- Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
-- Module Name:    FSM - Behavioral
-- Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
-- Target Devices: xc7z010clg400-1 (Zybo Z7-10)
--
-- Description:
--   Maquina de estados finitos (IDLE, SiftOut, SyncData) que controla el
--   desplazamiento serie de 16 ciclos (enShift, nSYNC, LoadData) y la senal
--   DONE para el envio de datos hacia el DAC sincronizado con clkDiv.
--
-- Dependencies:
--   Ninguna
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity FSM is
    Port ( START   : in STD_LOGIC;
           nRST    : in STD_LOGIC;
           clkDiv  : in STD_LOGIC;
           DONE    : out STD_LOGIC;
           LoadData    : out STD_LOGIC;
           enShift : out STD_LOGIC;
           nSYNC   : out STD_LOGIC
           );
end FSM;

architecture Behavioral of FSM is
    type estados_FSM is(IDLE, SiftOut, SyncData);
     signal est_act, est_sig: estados_FSM;
     signal ShiftCounter : integer range 0 to 15 := 0;
    constant C_FIN_CUENTA : integer := 15;
begin
--Proceso secuencial
    process (clkDiv, nRST)
    begin
        if nRST='0' then
            est_act <=IDLE;
            ShiftCounter <= 0;
        elsif rising_edge(clkDiv) then
            est_act<= est_sig;
            if est_act = SiftOut then
                if ShiftCounter < C_FIN_CUENTA then
                    ShiftCounter <= ShiftCounter + 1;

                else
                    ShiftCounter <= 0;
                end if;
            else
                ShiftCounter <= 0;
            end if;
        end if;
    end process;

    process(START, est_act, ShiftCounter)
    begin
        --Condiciones por defecto
        est_sig <= est_act;
        case est_act is
            when IDLE =>
                enShift <= '0';
                DONE <= '1';
                nSYNC <= '1';
                LoadData <= '1';
                if START='1' then
                    est_sig<= SiftOut;
                end if;

            when SiftOut =>
                enShift <= '1';
                DONE <= '0';
                nSYNC <= '0';
                LoadData <= '0';
                if ShiftCounter = C_FIN_CUENTA then
                    est_sig <= SyncData;
                end if;
                

            when SyncData =>
                enShift <= '0';
                DONE <= '0';
                nSYNC <= '1';
                LoadData <= '0';
                if START='0' then
                    est_sig<= IDLE;
                end if;

        end case;
    end process;        

end Behavioral;