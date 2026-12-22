# ZyboStation 4 — Generación y Análisis de Señales en SoC (Zybo Z7-10)

Sistema embebido híbrido (PS ARM Cortex-A9 + PL FPGA) sobre **Digilent Zybo Z7-10** que combina osciloscopio/adquisición, generador de funciones, filtrado FIR por hardware, control por mando SNES y captura de ondas dibujadas a mano mediante cámara IMX219[cite: 11, 12, 13, 15, 24].

## Hardware y periféricos
- **Placa:** Digilent Zybo Z7-10 (Zynq-7000)[cite: 12, 15, 16, 25]
- **Conversión:** Pmod AD1 (ADC) y Pmod DA2 (DAC) vía AXI Lite[cite: 12, 13, 14]
- **Visión:** Cámara IMX219 (I2C / MIPI CSI-2 + VDMA) para trazo en papel -> onda por DAC[cite: 12, 13, 14, 24]
- **Control:** Mando SNES (SPI/bit-banging por GPIO), pulsadores/switches en placa y GUI en Python por UART[cite: 12, 13, 14, 16, 25]

## Estructura de la carpeta
- `vhdl/` — Módulos VHDL, controladores y testbenches[cite: 7]
- `IP/` — IPs empaquetadas (`ADC_Controller_AXI`, `DAC_Controller_AXI`)[cite: 7]
- `constrains/` — Restricciones de pines (`Zybo-Z7-10-Master.xdc`)[cite: 7]
- `software/` — Código C (`main.c`) e interfaz Python (`zybo_gui.py`)[cite: 7]
- `PROYECTO VIVADO COMPLETO.pdf` — Memoria técnica completa[cite: 7, 9]

## Recursos y demostración
- **Utilización aproximada:** LUT ~9%, FF ~5%, BRAM 20%, DSP ~1%[cite: 22]
- **Vídeos:** https://drive.google.com/drive/folders/1swNjv5LdEAroFN%20YHPq%20nC4--KUB2txi?usp=sharing[cite: 25]
