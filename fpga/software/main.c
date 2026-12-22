/*********************************************************************************
 * Company:        Universidad Rey Juan Carlos
 * Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
 *
 * Create Date:    10/12/2026
 * Design Name:    Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
 * Module Name:    main.c - Aplicacion Bare-Metal (PS ARM Cortex-A9)
 * Project Name:   Integracion Camara IMX219, DAC/ADC y Mando SNES
 * Target Devices: xc7z010clg400-1 (Zybo Z7-10)
 *
 * Description:
 *   Aplicacion principal bare-metal en C para Zynq-7000. Controla el generador
 *   de ondas DAC (AXI), la adquisicion de medidas y filtro FIR hardware en ADC,
 *   la configuracion I2C/MIPI/VDMA de la camara IMX219 con extraccion de curvas
 *   sobre papel hacia el DAC y envio de depuracion UART (DBG1), los perifericos
 *   de placa (Zybo_IO_AXI), la lectura de mando SNES y teclado/GUI, ademas de
 *   los modos interactivos (Piano, Snake, Naves y Modo Secreto).
 *
 * Dependencies:
 *   stdio.h, platform.h, xil_printf.h, xil_io.h, xil_cache.h, xparameters.h,
 *   xuartps_hw.h, xgpiops.h, xiicps.h, sleep.h
 *********************************************************************************/

#include <stdio.h>
#include "platform.h"
#include "xil_printf.h"
#include "xil_io.h"
#include "xil_cache.h"
#include "xparameters.h"
#include "xuartps_hw.h"
#include "xgpiops.h"
#include "xiicps.h"
#include "sleep.h"

/* Direcciones base del Address Editor */
#define GPIO_SNES_BASE      0x41200000U
#define DAC_AXI_BASE        0x43C00000U
#define ADC_AXI_BASE        0x43C10000U
#define VDMA_BASE           0x43000000U
#define MIPI_CSI2_BASE      0x43C20000U
#define MIPI_DPHY_BASE      0x43C30000U
#define ZYBO_IO_AXI_BASE    0x43C40000U

/* Offsets reales de tu IP Zybo_IO_AXI */
#define ZYBO_IO_REG_OUT     0x00U   /* [2:0] = RGB, [6:3] = LD3..LD0 */
#define ZYBO_IO_REG_IN      0x04U   /* [3:0] = SW3..SW0, [7:4] = BTN3..BTN0 */

/* Parametros de Camara / VDMA */
#define CAM_GPIO_PIN        54
#define IMX219_ADDR         0x10
#define IIC_SCLK_RATE       100000

#define VDMA_BUF0           0x10000000U
#define VDMA_BUF1           0x10200000U
#define VDMA_BUF2           0x10400000U
#define CAM_W               1280U
#define CAM_H               720U
#define CAM_BYTES_PER_PX    1U      /* RAW8 (salida de axis_subset_converter_0) */
#define CAM_STRIDE          (CAM_W * CAM_BYTES_PER_PX)
#define CAM_Y_OFFSET        0U
#define N_PUNTOS_CURVA      256U
#define MIN_PX_TRAZO        2U
#define CAM_CUENTA_ATRAS_S  5
#define CAM_INVERTIR_Y      1       /* Cambia a 0 si la onda sale boca abajo */

/* Offsets AXI VDMA S2MM */
#define VDMA_S2MM_CR        0x30U
#define VDMA_S2MM_SR        0x34U
#define VDMA_S2MM_VSIZE     0xA0U
#define VDMA_S2MM_HSIZE     0xA4U
#define VDMA_S2MM_STRIDE    0xA8U
#define VDMA_S2MM_ADDR1     0xACU
#define VDMA_S2MM_ADDR2     0xB0U
#define VDMA_S2MM_ADDR3     0xB4U

/* Offsets DAC_Controller_AXI */
#define REG_WREN            0x00
#define REG_DATA            0x04
#define REG_ADDR            0x08
#define REG_START           0x0C

/* Offsets ADC_Controller_AXI */
#define ADC_REG_START       0x00
#define ADC_REG_ADDR_RD     0x04
#define ADC_REG_FULL        0x08
#define ADC_REG_DATA_RD     0x0C

/* Comandos de control en ADC_REG_START: bit 0 = START, bit 1 = fir_en */
#define ADC_CMD_STOP        0x00U
#define ADC_CMD_RAW         0x01U
#define ADC_CMD_FIR_HW      0x03U

#define N_SAMPLES           16384
#define ADC_FS_HZ           100000U
#define UMBRAL_BAJO         2006U
#define UMBRAL_ALTO         2090U

/* Mascaras de botones segun snes_reader.vhd (logica positiva: 1 = pulsado) */
#define BTN_B               (1 << 0)
#define BTN_Y               (1 << 1)
#define BTN_SELECT          (1 << 2)
#define BTN_START           (1 << 3)
#define BTN_UP              (1 << 4)
#define BTN_DOWN            (1 << 5)
#define BTN_LEFT            (1 << 6)
#define BTN_RIGHT           (1 << 7)
#define BTN_A               (1 << 8)
#define BTN_X               (1 << 9)
#define BTN_L               (1 << 10)
#define BTN_R               (1 << 11)

#define NUM_OPCIONES        7
#define NUM_TECLAS_PIANO    8

/* Estados principales del sistema */
#define EST_MENU_PRINCIPAL  0
#define EST_MENU_EXTRAS     1
#define EST_PIANO           2
#define EST_SNAKE           3
#define EST_SECRETO         4
#define EST_NAVES           5

/* Parametros de Snake */
#define SNAKE_W             24
#define SNAKE_H             12
#define SNAKE_MAX_LEN       128

/* Parametros de Naves SNES */
#define NAVE_W              24
#define NAVE_H              12
#define MAX_BALAS           12
#define MAX_ENEM            8

/* Combinacion secreta en Juegos y Extras: UP, UP, DOWN, DOWN, LEFT, RIGHT */
#define COMBO_LEN           6
static const u32 COMBO_SECRETO[COMBO_LEN] = {
BTN_UP, BTN_UP, BTN_DOWN, BTN_DOWN, BTN_LEFT, BTN_RIGHT };

typedef struct {
	const char *nombre;
	u16 dac_val;
	u8 r;
	u8 g;
	u8 b;
} nota_piano_t;

/* 8 escalones de 0.00V a 3.30V con color RGB asociado */
static const nota_piano_t PIANO_ESCALONES[NUM_TECLAS_PIANO] = { {
		"Nota 1 (0.00V)", 0U, 0U, 0U, 0U },
		{ "Nota 2 (0.47V)", 585U, 0U, 0U, 1U }, { "Nota 3 (0.94V)", 1170U, 0U,
				1U, 1U }, { "Nota 4 (1.41V)", 1755U, 0U, 1U, 0U }, {
				"Nota 5 (1.89V)", 2340U, 1U, 1U, 0U }, { "Nota 6 (2.36V)",
				2925U, 1U, 0U, 1U }, { "Nota 7 (2.83V)", 3510U, 1U, 0U, 0U }, {
				"Nota 8 (3.30V)", 4095U, 1U, 1U, 1U } };

/* Tabla seno de 256 puntos (0..4095) */
static const u16 SINE_LUT[256] = { 2048, 2098, 2148, 2198, 2248, 2298, 2348,
		2398, 2447, 2496, 2545, 2594, 2642, 2690, 2737, 2784, 2831, 2877, 2923,
		2968, 3013, 3057, 3100, 3143, 3185, 3226, 3267, 3307, 3346, 3385, 3423,
		3459, 3495, 3530, 3565, 3598, 3630, 3662, 3692, 3722, 3750, 3777, 3804,
		3829, 3853, 3876, 3898, 3919, 3939, 3958, 3975, 3992, 4007, 4021, 4034,
		4045, 4056, 4065, 4073, 4080, 4085, 4089, 4093, 4094, 4095, 4094, 4093,
		4089, 4085, 4080, 4073, 4065, 4056, 4045, 4034, 4021, 4007, 3992, 3975,
		3958, 3939, 3919, 3898, 3876, 3853, 3829, 3804, 3777, 3750, 3722, 3692,
		3662, 3630, 3598, 3565, 3530, 3495, 3459, 3423, 3385, 3346, 3307, 3267,
		3226, 3185, 3143, 3100, 3057, 3013, 2968, 2923, 2877, 2831, 2784, 2737,
		2690, 2642, 2594, 2545, 2496, 2447, 2398, 2348, 2298, 2248, 2198, 2148,
		2098, 2048, 1997, 1947, 1897, 1847, 1797, 1747, 1697, 1648, 1599, 1550,
		1501, 1453, 1405, 1358, 1311, 1264, 1218, 1172, 1127, 1082, 1038, 995,
		952, 910, 869, 828, 788, 749, 710, 672, 636, 600, 565, 530, 497, 465,
		433, 403, 373, 345, 318, 291, 266, 242, 219, 197, 176, 156, 137, 120,
		103, 88, 74, 61, 50, 39, 30, 22, 15, 10, 6, 2, 1, 0, 1, 2, 6, 10, 15,
		22, 30, 39, 50, 61, 74, 88, 103, 120, 137, 156, 176, 197, 219, 242, 266,
		291, 318, 345, 373, 403, 433, 465, 497, 530, 565, 600, 636, 672, 710,
		749, 788, 828, 869, 910, 952, 995, 1038, 1082, 1127, 1172, 1218, 1264,
		1311, 1358, 1405, 1453, 1501, 1550, 1599, 1648, 1697, 1747, 1797, 1847,
		1897, 1947, 1997 };

/* Configuracion IMX219: 1280x720, 2-lane MIPI, RAW10, PLL reducido para Zybo Z7-10 */
typedef struct {
	u16 reg;
	u8 val;
} imx219_reg_t;

static const imx219_reg_t IMX219_720P_REGS[] = { { 0x0100, 0x00 }, /* Standby */
{ 0x30EB, 0x05 }, { 0x30EB, 0x0C }, { 0x300A, 0xFF }, { 0x300B, 0xFF }, {
		0x30EB, 0x05 }, { 0x30EB, 0x09 }, { 0x0114, 0x01 }, /* 2 lanes */
{ 0x0128, 0x00 }, { 0x012A, 0x18 }, { 0x012B, 0x00 }, { 0x0160, 0x06 }, {
		0x0161, 0xAA }, { 0x0162, 0x0D }, { 0x0163, 0x78 }, { 0x0164, 0x01 }, {
		0x0165, 0x68 }, { 0x0166, 0x0B }, { 0x0167, 0x67 }, { 0x0168, 0x02 }, {
		0x0169, 0x00 }, { 0x016A, 0x07 }, { 0x016B, 0x9F }, { 0x016C, 0x05 }, {
		0x016D, 0x00 }, /* X output size = 1280 */
{ 0x016E, 0x02 }, { 0x016F, 0xD0 }, /* Y output size = 720 */
{ 0x0170, 0x01 }, { 0x0171, 0x01 }, { 0x0174, 0x01 }, { 0x0175, 0x01 }, /* Binning X/Y = 2 */
{ 0x018C, 0x0A }, { 0x018D, 0x0A }, /* RAW10 */
{ 0x0301, 0x05 }, { 0x0303, 0x01 }, { 0x0304, 0x03 }, { 0x0305, 0x03 }, {
		0x0306, 0x00 }, { 0x0307, 0x20 }, /* PLL velocidad reducida */
{ 0x0309, 0x0A }, { 0x030B, 0x01 }, { 0x030C, 0x00 }, { 0x030D, 0x72 }, {
		0x455E, 0x00 }, { 0x471E, 0x4B }, { 0x4767, 0x0F }, { 0x4750, 0x14 }, {
		0x4540, 0x00 }, { 0x47B4, 0x14 }, { 0x4713, 0x30 }, { 0x478B, 0x10 }, {
		0x478F, 0x10 }, { 0x4793, 0x10 }, { 0x4797, 0x0E }, { 0x479B, 0x0E }, {
		0x0157, 0x80 }, /* Ganancia analogica intermedia */
{ 0x015A, 0x04 }, { 0x015B, 0x00 }, /* Exposicion intermedia */
{ 0x0100, 0x01 } /* Stream ON */
};

/* Instancia GPIO PS para CAM_GPIO */
static XGpioPs GpioPsInst;
static int gpio_ps_ok = 0;

/* Registro sombra para no pisar RGB y LEDs al escribir en 0x00 */
static u32 zybo_io_out_shadow = 0U;

/* Variables de estado globales */
int estado_app = EST_MENU_PRINCIPAL;
int opcion_sel = 0;
int extras_sel = 0;
int secreto_desb = 0;
int combo_idx = 0;

int forma_onda = 0; /* 0: Senoidal, 1: Cuadrada, 2: Triangular, 3: Diente Sierra */
int amplitud = 16; /* 1 a 16 */
int freq_factor = 2; /* 1, 2, 4 u 8 ciclos por vuelta de RAM */
int dac_aplicado = 1; /* 1: sincronizado con DAC, 0: pendiente de aplicar */
int modo_spyder = 0; /* 1: envia imagen 160x90 + curva por UART al capturar */
int nota_actual = 0; /* 0..7 */

/* Variables de Snake */
int snake_x[SNAKE_MAX_LEN];
int snake_y[SNAKE_MAX_LEN];
int snake_len = 3;
int snake_dx = 1;
int snake_dy = 0;
int food_x = 10;
int food_y = 6;
int snake_score = 0;
int snake_over = 0;
int snake_pausa = 0;
u32 rng_seed = 12345U;

/* Variables de Naves SNES */
int nave_x = NAVE_W / 2;
int nave_y = NAVE_H - 2;
int nave_vidas = 4;
int nave_bombas = 3;
int nave_escudo = 0;
int nave_cd_esc = 0;
int nave_score = 0;
int nave_over = 0;
int nave_pausa = 0;
int nave_flash = 0;
int bala_x[MAX_BALAS];
int bala_y[MAX_BALAS];
int bala_act[MAX_BALAS];
int enem_x[MAX_ENEM];
int enem_y[MAX_ENEM];
int enem_act[MAX_ENEM];

/* Variables de Modo Secreto y Switches en Menu */
int secreto_disco = 1;
u32 secreto_tick = 0U;
u32 sw_anterior = 0xFFU;
u32 sw_menu_ant = 0xFFU;

const char *nombres_onda[4] = { "Senoidal", "Cuadrada", "Triangular",
		"Diente Sierra" };

void pintar_menu(void);
void pintar_menu_extras(void);
void pintar_piano(void);
void aplicar_parametros_dac(void);

static const char *etiqueta_rgb(u8 r, u8 g, u8 b) {
	if (r && g && b)
		return "BLANCO";
	if (r && g)
		return "AMARILLO";
	if (r && b)
		return "MAGENTA";
	if (g && b)
		return "CIAN";
	if (r)
		return "ROJO";
	if (g)
		return "VERDE";
	if (b)
		return "AZUL";
	return "APAGADO";
}

static void init_gpio_ps(void) {
	XGpioPs_Config *cfg = XGpioPs_LookupConfig(XPAR_XGPIOPS_0_DEVICE_ID);
	if (cfg == NULL)
		return;
	if (XGpioPs_CfgInitialize(&GpioPsInst, cfg, cfg->BaseAddr) != XST_SUCCESS)
		return;

	XGpioPs_SetDirectionPin(&GpioPsInst, CAM_GPIO_PIN, 1);
	XGpioPs_SetOutputEnablePin(&GpioPsInst, CAM_GPIO_PIN, 1);
	gpio_ps_ok = 1;
}

/* Control de RGB, 4 LEDs, 4 Switches y 4 Pulsadores via Zybo_IO_AXI */
static void set_rgb_led(u8 r, u8 g, u8 b) {
	u32 rgb = ((u32) (b ? 1U : 0U) << 2) | ((u32) (g ? 1U : 0U) << 1)
			| ((u32) (r ? 1U : 0U) << 0);
	zybo_io_out_shadow = (zybo_io_out_shadow & ~0x07U) | (rgb & 0x07U);
	Xil_Out32(ZYBO_IO_AXI_BASE + ZYBO_IO_REG_OUT, zybo_io_out_shadow);
}

static void set_leds4(u32 mask4) {
	zybo_io_out_shadow = (zybo_io_out_shadow & ~0x78U) | ((mask4 & 0x0FU) << 3);
	Xil_Out32(ZYBO_IO_AXI_BASE + ZYBO_IO_REG_OUT, zybo_io_out_shadow);
}

static u32 leer_switches4(void) {
	return Xil_In32(ZYBO_IO_AXI_BASE + ZYBO_IO_REG_IN) & 0x0FU;
}

static u32 leer_botones4(void) {
	return (Xil_In32(ZYBO_IO_AXI_BASE + ZYBO_IO_REG_IN) >> 4) & 0x0FU;
}

/* Muestra la amplitud (1..16) como barra de 1 a 4 LEDs encima de los switches */
static void leds_barra_amplitud(void) {
	if (amplitud <= 4)
		set_leds4(0x01U);
	else if (amplitud <= 8)
		set_leds4(0x03U);
	else if (amplitud <= 12)
		set_leds4(0x07U);
	else
		set_leds4(0x0FU);
}

/* Escribe un valor constante (DC) en toda la tabla del DAC */
static void dac_set_dc(u16 valor12) {
	u32 i;
	u32 muestra = ((u32) valor12) & 0x0FFFU;

	Xil_Out32(DAC_AXI_BASE + REG_START, 0);
	for (i = 0U; i < (u32) N_SAMPLES; i++) {
		Xil_Out32(DAC_AXI_BASE + REG_ADDR, i);
		Xil_Out32(DAC_AXI_BASE + REG_DATA, muestra);
		Xil_Out32(DAC_AXI_BASE + REG_WREN, 1);
		Xil_Out32(DAC_AXI_BASE + REG_WREN, 0);
	}
	Xil_Out32(DAC_AXI_BASE + REG_START, 1);
	Xil_Out32(DAC_AXI_BASE + REG_START, 0);
	dac_aplicado = 1;
}

/* ================= MODO PIANO ================= */
static void tocar_nota_piano(int idx) {
	const nota_piano_t *n;

	if (idx < 0)
		idx = 0;
	if (idx >= NUM_TECLAS_PIANO)
		idx = NUM_TECLAS_PIANO - 1;
	nota_actual = idx;
	n = &PIANO_ESCALONES[nota_actual];

	dac_set_dc(n->dac_val);
	set_rgb_led(n->r, n->g, n->b);
	set_leds4((u32) (nota_actual + 1));
	pintar_piano();
}

void pintar_piano(void) {
	const nota_piano_t *n = &PIANO_ESCALONES[nota_actual];
	u32 mv = ((u32) n->dac_val * 3300U) / 4095U;
	int nivel_barra = (nota_actual * 16) / (NUM_TECLAS_PIANO - 1);
	char barra[17];
	int k;

	for (k = 0; k < 16; k++) {
		barra[k] = (k <= nivel_barra) ? '#' : '-';
	}
	barra[16] = '\0';

	xil_printf("\033[2J\033[H");
	xil_printf("======================================================\r\n");
	xil_printf("         MODO PIANO DE TENSION (0.00V - 3.30V)        \r\n");
	xil_printf("======================================================\r\n");
	xil_printf(" Teclado : 1..8 o Z X C V B N M , = escalones        \r\n");
	xil_printf("           A/D = bajar/subir escalon | Q = volver     \r\n");
	xil_printf(" Mando   : B,Y,A,X,L,R y Arriba/Abajo = escalones     \r\n");
	xil_printf(
			"           SELECT o START = volver a Extras           \r\n\r\n");

	xil_printf(" Escalon : %s\r\n", n->nombre);
	xil_printf(" Salida  : %u.%03u V (DAC=%u/4095)\r\n", mv / 1000U, mv % 1000U,
			(unsigned int) n->dac_val);
	xil_printf(" Nivel   : [%s]\r\n", barra);
	xil_printf(" LED RGB : %s | 4 LEDs = %d (binario)\r\n",
			etiqueta_rgb(n->r, n->g, n->b), nota_actual + 1);
	xil_printf("------------------------------------------------------\r\n");
}

/* ================= JUEGO SNAKE ================= */
static u32 next_rand(void) {
	rng_seed = (rng_seed * 1103515245U) + 12345U;
	return (rng_seed >> 16) & 0x7FFFU;
}

static void snake_colocar_comida(void) {
	int tries, i, choca;
	for (tries = 0; tries < 100; tries++) {
		int fx = (int) (next_rand() % SNAKE_W);
		int fy = (int) (next_rand() % SNAKE_H);
		choca = 0;
		for (i = 0; i < snake_len; i++) {
			if (snake_x[i] == fx && snake_y[i] == fy) {
				choca = 1;
				break;
			}
		}
		if (!choca) {
			food_x = fx;
			food_y = fy;
			return;
		}
	}
}

static void pintar_snake(int limpiar_todo) {
	int x, y, i;
	char fila[SNAKE_W + 1];
	u32 sw = leer_switches4();

	if (limpiar_todo) {
		xil_printf("\033[2J\033[H");
	} else {
		xil_printf("\033[H");
	}

	xil_printf("================ SNAKE ZYBO Z7-10 ================\r\n");
	xil_printf(" Puntos: %2d | Vel(SW0-1): %u | %s        \r\n", snake_score,
			(unsigned int) (sw & 0x03U) + 1U,
			snake_over ?
					"GAME OVER (A=reintentar)" :
					(snake_pausa ? "PAUSA" : "JUGANDO"));
	xil_printf(" +------------------------+\r\n");

	for (y = 0; y < SNAKE_H; y++) {
		for (x = 0; x < SNAKE_W; x++) {
			char c = ' ';
			if (x == food_x && y == food_y)
				c = '*';
			for (i = 0; i < snake_len; i++) {
				if (snake_x[i] == x && snake_y[i] == y) {
					c = (i == 0) ? '@' : 'o';
					break;
				}
			}
			fila[x] = c;
		}
		fila[SNAKE_W] = '\0';
		xil_printf(" |%s|\r\n", fila);
	}

	xil_printf(" +------------------------+\r\n");
	xil_printf(" Cruceta/WASD = mover | START/P = pausa | Q/SEL = salir\r\n");
}

static void iniciar_snake(void) {
	snake_len = 3;
	snake_x[0] = SNAKE_W / 2;
	snake_y[0] = SNAKE_H / 2;
	snake_x[1] = SNAKE_W / 2 - 1;
	snake_y[1] = SNAKE_H / 2;
	snake_x[2] = SNAKE_W / 2 - 2;
	snake_y[2] = SNAKE_H / 2;
	snake_dx = 1;
	snake_dy = 0;
	snake_score = 0;
	snake_over = 0;
	snake_pausa = 0;
	snake_colocar_comida();
	set_rgb_led(0U, 1U, 0U);
	set_leds4(0U);
	pintar_snake(1);
}

static void paso_snake(void) {
	int i, nx, ny;

	if (snake_over || snake_pausa)
		return;

	nx = snake_x[0] + snake_dx;
	ny = snake_y[0] + snake_dy;

	if (nx < 0 || nx >= SNAKE_W || ny < 0 || ny >= SNAKE_H) {
		snake_over = 1;
		set_rgb_led(1U, 0U, 0U);
		pintar_snake(0);
		return;
	}

	for (i = 0; i < snake_len; i++) {
		if (snake_x[i] == nx && snake_y[i] == ny) {
			snake_over = 1;
			set_rgb_led(1U, 0U, 0U);
			pintar_snake(0);
			return;
		}
	}

	if (nx == food_x && ny == food_y) {
		if (snake_len < SNAKE_MAX_LEN)
			snake_len++;
		snake_score++;
		set_leds4((u32) snake_score & 0x0FU);
		set_rgb_led(1U, 1U, 0U);
		for (i = snake_len - 1; i > 0; i--) {
			snake_x[i] = snake_x[i - 1];
			snake_y[i] = snake_y[i - 1];
		}
		snake_x[0] = nx;
		snake_y[0] = ny;
		snake_colocar_comida();
	} else {
		set_rgb_led(0U, 1U, 0U);
		for (i = snake_len - 1; i > 0; i--) {
			snake_x[i] = snake_x[i - 1];
			snake_y[i] = snake_y[i - 1];
		}
		snake_x[0] = nx;
		snake_y[0] = ny;
	}

	pintar_snake(0);
}

/* ================= JUEGO NAVES SNES (12 BOTONES) ================= */
static void naves_leds_vidas(void) {
	if (nave_vidas >= 4)
		set_leds4(0x0FU);
	else if (nave_vidas == 3)
		set_leds4(0x07U);
	else if (nave_vidas == 2)
		set_leds4(0x03U);
	else if (nave_vidas == 1)
		set_leds4(0x01U);
	else
		set_leds4(0x00U);
}

static void naves_disparar(int x, int y) {
	int i;
	if (x < 0 || x >= NAVE_W || y < 0)
		return;
	for (i = 0; i < MAX_BALAS; i++) {
		if (!bala_act[i]) {
			bala_act[i] = 1;
			bala_x[i] = x;
			bala_y[i] = y;
			return;
		}
	}
}

static void pintar_naves(int limpiar_todo) {
	int x, y, i;
	char fila[NAVE_W + 1];

	if (limpiar_todo) {
		xil_printf("\033[2J\033[H");
	} else {
		xil_printf("\033[H");
	}

	xil_printf("============== DEFENSOR ZYBO (12 BTN) ==============\r\n");
	xil_printf(" Pts:%3d | Vid:%d | EMP:%d | Esc:%s | %s      \r\n", nave_score,
			nave_vidas, nave_bombas,
			(nave_escudo > 0) ? "ON " : ((nave_cd_esc == 0) ? "OK " : "..."),
			nave_over ?
					"GAME OVER (A=reint)" : (nave_pausa ? "PAUSA" : "JUGANDO"));
	xil_printf(" +------------------------+\r\n");

	for (y = 0; y < NAVE_H; y++) {
		for (x = 0; x < NAVE_W; x++) {
			char c = ' ';
			for (i = 0; i < MAX_BALAS; i++) {
				if (bala_act[i] && bala_x[i] == x && bala_y[i] == y) {
					c = '|';
					break;
				}
			}
			for (i = 0; i < MAX_ENEM; i++) {
				if (enem_act[i] && enem_x[i] == x && enem_y[i] == y) {
					c = 'V';
					break;
				}
			}
			if (x == nave_x && y == nave_y) {
				c = (nave_escudo > 0) ? 'O' : '^';
			}
			fila[x] = c;
		}
		fila[NAVE_W] = '\0';
		xil_printf(" |%s|\r\n", fila);
	}

	xil_printf(" +------------------------+\r\n");
	xil_printf(" Cruceta=mover | A=laser | B=doble | L/R=dash       \r\n");
	xil_printf(" X=escudo | Y=bomba EMP | START=pausa | SEL=salir   \r\n");
}

static void iniciar_naves(void) {
	int i;
	nave_x = NAVE_W / 2;
	nave_y = NAVE_H - 2;
	nave_vidas = 4;
	nave_bombas = 3;
	nave_escudo = 0;
	nave_cd_esc = 0;
	nave_score = 0;
	nave_over = 0;
	nave_pausa = 0;
	nave_flash = 0;
	for (i = 0; i < MAX_BALAS; i++)
		bala_act[i] = 0;
	for (i = 0; i < MAX_ENEM; i++)
		enem_act[i] = 0;
	set_rgb_led(0U, 1U, 0U);
	naves_leds_vidas();
	pintar_naves(1);
}

static void paso_naves(u32 tick) {
	int i, j;

	if (nave_over || nave_pausa)
		return;

	if (nave_escudo > 0)
		nave_escudo--;
	if (nave_cd_esc > 0)
		nave_cd_esc--;
	if (nave_flash > 0)
		nave_flash--;

	for (i = 0; i < MAX_BALAS; i++) {
		if (bala_act[i]) {
			bala_y[i]--;
			if (bala_y[i] < 0)
				bala_act[i] = 0;
		}
	}

	for (i = 0; i < MAX_BALAS; i++) {
		if (!bala_act[i])
			continue;
		for (j = 0; j < MAX_ENEM; j++) {
			if (enem_act[j] && bala_x[i] == enem_x[j]
					&& bala_y[i] == enem_y[j]) {
				bala_act[i] = 0;
				enem_act[j] = 0;
				nave_score++;
				break;
			}
		}
	}

	if ((tick % 4U) == 0U) {
		for (j = 0; j < MAX_ENEM; j++) {
			if (enem_act[j]) {
				enem_y[j]++;
				if (enem_y[j] >= NAVE_H) {
					enem_act[j] = 0;
					if (nave_escudo == 0) {
						nave_vidas--;
						nave_flash = 3;
						naves_leds_vidas();
					}
				}
			}
		}

		if ((next_rand() % 100U) < 45U) {
			for (j = 0; j < MAX_ENEM; j++) {
				if (!enem_act[j]) {
					enem_act[j] = 1;
					enem_x[j] = (int) (next_rand() % NAVE_W);
					enem_y[j] = 0;
					break;
				}
			}
		}
	}

	for (j = 0; j < MAX_ENEM; j++) {
		if (!enem_act[j])
			continue;
		for (i = 0; i < MAX_BALAS; i++) {
			if (bala_act[i] && bala_x[i] == enem_x[j]
					&& bala_y[i] == enem_y[j]) {
				bala_act[i] = 0;
				enem_act[j] = 0;
				nave_score++;
				break;
			}
		}
		if (enem_act[j] && enem_x[j] == nave_x && enem_y[j] == nave_y) {
			enem_act[j] = 0;
			if (nave_escudo == 0) {
				nave_vidas--;
				nave_flash = 3;
				naves_leds_vidas();
			} else {
				nave_score++;
			}
		}
	}

	if (nave_vidas <= 0) {
		nave_vidas = 0;
		nave_over = 1;
		naves_leds_vidas();
		set_rgb_led(1U, 0U, 0U);
	} else if (nave_flash > 0) {
		set_rgb_led(1U, 0U, 0U);
	} else if (nave_escudo > 0) {
		set_rgb_led(0U, 1U, 1U);
	} else {
		set_rgb_led(0U, 1U, 0U);
	}

	pintar_naves(0);
}

/* ================= MODO SECRETO (SWITCHES -> LEDS + DAC + DISCO RGB) ================= */
static void pintar_secreto(u32 sw, u16 dac_val) {
	u32 mv = ((u32) dac_val * 3300U) / 4095U;
	xil_printf("\033[H");
	xil_printf("======================================================\r\n");
	xil_printf("       *** MODO SECRETO DESBLOQUEADO (GTA/IO) ***     \r\n");
	xil_printf("======================================================\r\n");
	xil_printf(" Switches (SW3..SW0) : %u%u%u%u (Valor = %2u/15)        \r\n",
			(unsigned int) ((sw >> 3) & 1U), (unsigned int) ((sw >> 2) & 1U),
			(unsigned int) ((sw >> 1) & 1U), (unsigned int) (sw & 1U),
			(unsigned int) sw);
	xil_printf(" LEDs (LD3..LD0)     : Espejo directo de Switches     \r\n");
	xil_printf(" DAC Salida DC       : %u.%03u V (%4u/4095)           \r\n",
			mv / 1000U, mv % 1000U, (unsigned int) dac_val);
	xil_printf(" RGB Disco           : %s (Pulsa A/Espacio = toggle)  \r\n",
			secreto_disco ? "ACTIVO  " : "PAUSADO ");
	xil_printf("------------------------------------------------------\r\n");
	xil_printf(" Pulsa SELECT, START o Q para volver a Extras         \r\n");
}

static void entrar_modo_secreto(void) {
	estado_app = EST_SECRETO;
	secreto_desb = 1;
	secreto_disco = 1;
	secreto_tick = 0U;
	sw_anterior = 0xFFU;
	xil_printf("\033[2J\033[H");
}

/* ================= SUBMENU JUEGOS Y EXTRAS ================= */
void pintar_menu_extras(void) {
	int total = secreto_desb ? 4 : 3;
	if (extras_sel >= total)
		extras_sel = 0;

	xil_printf("\033[2J\033[H");
	xil_printf("======================================================\r\n");
	xil_printf("               MODO JUEGOS Y EXTRAS                   \r\n");
	xil_printf("======================================================\r\n");
	xil_printf(" Cruceta / W,S = elegir | A / Enter = entrar          \r\n");
	xil_printf(
			" SELECT / Q    = volver al menu principal             \r\n\r\n");

	xil_printf(" %s 1. Modo Piano  : Tension 0-3.3V + RGB + 4 LEDs\r\n",
			(extras_sel == 0) ? "->" : "  ");
	xil_printf(" %s 2. Juego Snake : Cruceta/WASD + Vel por Switches\r\n",
			(extras_sel == 1) ? "->" : "  ");
	xil_printf(" %s 3. Naves SNES  : Dispara/Dash/Escudo/EMP (12 btn)\r\n",
			(extras_sel == 2) ? "->" : "  ");
	if (secreto_desb) {
		xil_printf(" %s 4. [SECRETO]   : Switches -> LEDs + DAC + Disco\r\n",
				(extras_sel == 3) ? "->" : "  ");
	} else {
		xil_printf("    ?. [BLOQUEADO] : (Prueba un truco de cruceta...)\r\n");
	}
	xil_printf("------------------------------------------------------\r\n");
}

/* ================= CAMARA Y FUNCIONES ORIGINALES ================= */
static int imx219_write_reg(XIicPs *iic, u16 reg, u8 val) {
	u8 buf[3];
	int st;
	buf[0] = (u8) ((reg >> 8) & 0xFFU);
	buf[1] = (u8) (reg & 0xFFU);
	buf[2] = val;
	st = XIicPs_MasterSendPolled(iic, buf, 3, IMX219_ADDR);
	if (st != XST_SUCCESS)
		return st;
	while (XIicPs_BusIsBusy(iic))
		;
	return XST_SUCCESS;
}

void a_binario12(u32 val, char *buf) {
	int b;
	for (b = 0; b < 12; b++) {
		buf[b] = ((val >> (11 - b)) & 1U) ? '1' : '0';
	}
	buf[12] = '\0';
}

static int mediana3(int a, int b, int c) {
	if (a > b) {
		int t = a;
		a = b;
		b = t;
	}
	if (b > c) {
		int t = b;
		b = c;
		c = t;
	}
	if (a > b) {
		int t = a;
		a = b;
		b = t;
	}
	return b;
}

static void pintar_preview_ascii(const int *onda_norm) {
	int fila, col;
	char linea[33];

	xil_printf("[PREVIEW ONDA CAPTURADA]\r\n");
	for (fila = 7; fila >= 0; fila--) {
		int nivel_min = (fila * 4096) / 8;
		int nivel_max = ((fila + 1) * 4096) / 8;

		for (col = 0; col < 32; col++) {
			int idx = (col * (int) N_PUNTOS_CURVA) / 32;
			int v = onda_norm[idx];
			if (v >= nivel_min && v < nivel_max)
				linea[col] = '*';
			else if (fila == 3 || fila == 4)
				linea[col] = '-';
			else
				linea[col] = ' ';
		}
		linea[32] = '\0';
		xil_printf(" |%s|\r\n", linea);
	}
	xil_printf(" +--------------------------------+\r\n");
}

static void enviar_debug_spyder(u8 umbral, const int *y_curva_out) {
	u32 x, y, k;

	XUartPs_SendByte(STDOUT_BASEADDRESS, 'D');
	XUartPs_SendByte(STDOUT_BASEADDRESS, 'B');
	XUartPs_SendByte(STDOUT_BASEADDRESS, 'G');
	XUartPs_SendByte(STDOUT_BASEADDRESS, '1');
	XUartPs_SendByte(STDOUT_BASEADDRESS, umbral);

	for (y = 0U; y < CAM_H; y += 8U) {
		for (x = 0U; x < CAM_W; x += 8U) {
			u32 addr = VDMA_BUF0 + (y * CAM_STRIDE) + (x * CAM_BYTES_PER_PX)
					+ CAM_Y_OFFSET;
			XUartPs_SendByte(STDOUT_BASEADDRESS, Xil_In8((INTPTR) addr));
		}
	}

	for (k = 0U; k < N_PUNTOS_CURVA; k++) {
		u16 yv = (u16) y_curva_out[k];
		XUartPs_SendByte(STDOUT_BASEADDRESS, (u8) (yv & 0xFFU));
		XUartPs_SendByte(STDOUT_BASEADDRESS, (u8) ((yv >> 8) & 0xFFU));
	}
}

void inicializar_camara(void) {
	XIicPs Iic;
	XIicPs_Config *IicConfig;
	u8 tx_id[2] = { 0x00, 0x00 };
	u8 rx_id[2] = { 0x00, 0x00 };
	int st;
	u32 idx, timeout;

	xil_printf("\r\n[CAM] Iniciando EMIO 54 + I2C + IMX219 + VDMA...\r\n");

	if (!gpio_ps_ok)
		init_gpio_ps();
	if (!gpio_ps_ok) {
		xil_printf("[CAM ERR] Init GPIO PS\r\n");
		return;
	}
	XGpioPs_WritePin(&GpioPsInst, CAM_GPIO_PIN, 0);
	usleep(10000);
	XGpioPs_WritePin(&GpioPsInst, CAM_GPIO_PIN, 1);
	usleep(20000);

	IicConfig = XIicPs_LookupConfig(XPAR_XIICPS_0_DEVICE_ID);
	if (IicConfig == NULL) {
		xil_printf("[CAM ERR] LookupConfig I2C\r\n");
		return;
	}
	XIicPs_CfgInitialize(&Iic, IicConfig, IicConfig->BaseAddress);
	XIicPs_SetSClk(&Iic, IIC_SCLK_RATE);

	st = XIicPs_MasterSendPolled(&Iic, tx_id, 2, IMX219_ADDR);
	xil_printf("[CAM] I2C Send st=%d\r\n", st);
	if (st != XST_SUCCESS)
		return;
	while (XIicPs_BusIsBusy(&Iic))
		;

	st = XIicPs_MasterRecvPolled(&Iic, rx_id, 2, IMX219_ADDR);
	xil_printf("[CAM] I2C Recv st=%d\r\n", st);
	if (st != XST_SUCCESS)
		return;
	while (XIicPs_BusIsBusy(&Iic))
		;

	u16 chip_id = ((u16) rx_id[0] << 8) | rx_id[1];
	xil_printf("[CAM] IMX219 Chip ID: 0x%04X %s\r\n", chip_id,
			(chip_id == 0x0219) ? "(OK)" : "(ERROR)");
	if (chip_id != 0x0219)
		return;

	u32 n_regs = sizeof(IMX219_720P_REGS) / sizeof(IMX219_720P_REGS[0]);
	for (idx = 0U; idx < n_regs; idx++) {
		if (imx219_write_reg(&Iic, IMX219_720P_REGS[idx].reg,
				IMX219_720P_REGS[idx].val) != XST_SUCCESS) {
			xil_printf("[CAM ERR] Fallo escribiendo reg 0x%04X\r\n",
					IMX219_720P_REGS[idx].reg);
			return;
		}
	}
	usleep(50000);

	Xil_Out32(MIPI_DPHY_BASE + 0x00U, 0x00000001U);
	Xil_Out32(MIPI_CSI2_BASE + 0x00U, 0x00000001U);
	usleep(1000);
	Xil_Out32(MIPI_DPHY_BASE + 0x00U, 0x00000002U);
	Xil_Out32(MIPI_CSI2_BASE + 0x00U, 0x00000002U);

	Xil_Out32(VDMA_BUF0, 0xAAAAAAAAU);
	Xil_DCacheFlushRange((INTPTR) VDMA_BUF0, 64);

	Xil_Out32(VDMA_BASE + VDMA_S2MM_CR, 0x00000004U);
	timeout = 100000U;
	while ((Xil_In32(VDMA_BASE + VDMA_S2MM_CR) & 0x00000004U) && timeout--)
		;

	Xil_Out32(VDMA_BASE + VDMA_S2MM_SR, 0xFFFFFFFFU);
	Xil_Out32(VDMA_BASE + VDMA_S2MM_CR, 0x00000003U);
	Xil_Out32(VDMA_BASE + VDMA_S2MM_ADDR1, VDMA_BUF0);
	Xil_Out32(VDMA_BASE + VDMA_S2MM_ADDR2, VDMA_BUF1);
	Xil_Out32(VDMA_BASE + VDMA_S2MM_ADDR3, VDMA_BUF2);
	Xil_Out32(VDMA_BASE + VDMA_S2MM_STRIDE, CAM_STRIDE);
	Xil_Out32(VDMA_BASE + VDMA_S2MM_HSIZE, CAM_STRIDE);
	Xil_Out32(VDMA_BASE + VDMA_S2MM_VSIZE, CAM_H);

	usleep(200000);
	xil_printf("[CAM] Streaming ON | VDMA S2MM_SR = 0x%08X\r\n",
			(unsigned int) Xil_In32(VDMA_BASE + VDMA_S2MM_SR));
	Xil_DCacheInvalidateRange((INTPTR) VDMA_BUF0, 64);
	xil_printf("[CAM] DDR[0]=0x%08X | DPHY_SR=0x%08X | CSI2_SR=0x%08X\r\n",
			(unsigned int) Xil_In32(VDMA_BUF0),
			(unsigned int) Xil_In32(MIPI_DPHY_BASE + 0x04U),
			(unsigned int) Xil_In32(MIPI_CSI2_BASE + 0x04U));
	sleep(2);
}

void capturar_onda_camara_a_dac(void) {
	u32 k, y, i;
	int seg;
	int y_curva[N_PUNTOS_CURVA];
	int y_filtrada[N_PUNTOS_CURVA];
	int onda_norm[N_PUNTOS_CURVA];
	int ultimo_y = (int) (CAM_H / 2U);
	int puntos_validos = 0;

	u32 x_ini = (CAM_W * 22U) / 100U;
	u32 x_fin = (CAM_W * 85U) / 100U;
	u32 y_ini = (CAM_H * 12U) / 100U;
	u32 y_fin = (CAM_H * 88U) / 100U;
	u32 roi_w = x_fin - x_ini;

	u8 val_min = 255U;
	u8 val_max = 0U;
	u32 umbral_calc;
	u8 umbral_auto;

	xil_printf("\r\n[CAMARA] Coloca la hoja sobre la camara...\r\n");
	set_rgb_led(1U, 1U, 0U);
	for (seg = CAM_CUENTA_ATRAS_S; seg > 0; seg--) {
		if (seg >= 4)
			set_leds4(0x0FU);
		else if (seg == 3)
			set_leds4(0x07U);
		else if (seg == 2)
			set_leds4(0x03U);
		else
			set_leds4(0x01U);
		xil_printf("  Capturando en %d...\r\n", seg);
		sleep(1);
	}
	set_leds4(0x00U);
	xil_printf("  Capturando!\r\n");

	Xil_DCacheInvalidateRange((INTPTR) VDMA_BUF0, CAM_STRIDE * CAM_H);

	for (k = 0U; k < N_PUNTOS_CURVA; k += 4U) {
		u32 x = x_ini + (k * roi_w) / N_PUNTOS_CURVA;
		for (y = y_ini; y < y_fin; y += 4U) {
			u32 addr = VDMA_BUF0 + (y * CAM_STRIDE) + (x * CAM_BYTES_PER_PX)
					+ CAM_Y_OFFSET;
			u8 val = Xil_In8((INTPTR) addr);
			if (val < val_min)
				val_min = val;
			if (val > val_max)
				val_max = val;
		}
	}

	umbral_calc = (u32) val_min + (((u32) (val_max - val_min) * 25U) / 100U);
	if (umbral_calc > (u32) val_min + 25U)
		umbral_calc = (u32) val_min + 25U;
	if (umbral_calc > 255U)
		umbral_calc = 255U;
	umbral_auto = (u8) umbral_calc;

	for (k = 0U; k < N_PUNTOS_CURVA; k++) {
		u32 x = x_ini + (k * roi_w) / N_PUNTOS_CURVA;
		int mejor_y = -1;
		u32 mejor_len = 0U;
		int seg_ini = -1;
		u32 seg_len = 0U;

		for (y = y_ini; y <= y_fin; y++) {
			int es_oscuro = 0;
			if (y < y_fin) {
				u32 addr = VDMA_BUF0 + (y * CAM_STRIDE) + (x * CAM_BYTES_PER_PX)
						+ CAM_Y_OFFSET;
				if (Xil_In8((INTPTR) addr) < umbral_auto)
					es_oscuro = 1;
			}

			if (es_oscuro) {
				if (seg_ini < 0)
					seg_ini = (int) y;
				seg_len++;
			} else if (seg_ini >= 0) {
				int toca_borde = (seg_ini == (int) y_ini)
						|| ((int) y == (int) y_fin);
				if (!toca_borde && seg_len >= MIN_PX_TRAZO && seg_len <= 60U
						&& seg_len > mejor_len) {
					mejor_len = seg_len;
					mejor_y = seg_ini + (int) (seg_len / 2U);
				}
				seg_ini = -1;
				seg_len = 0U;
			}
		}

		if (mejor_y >= 0) {
			ultimo_y = mejor_y;
			y_curva[k] = ultimo_y;
			puntos_validos++;
		} else {
			y_curva[k] = ultimo_y;
		}
	}

	if (puntos_validos < (int) (N_PUNTOS_CURVA / 8U)) {
		set_rgb_led(1U, 0U, 0U);
		usleep(250000);
		set_rgb_led(0U, 0U, 0U);
		leds_barra_amplitud();
		pintar_menu();
		xil_printf("\r\n[AVISO CAMARA] Poco trazo detectado (%u/%u col).\r\n",
				(unsigned int) puntos_validos, (unsigned int) N_PUNTOS_CURVA);
		xil_printf("[BRILLO] Min=%u | Max=%u | Umbral=%u | VDMA_SR=0x%08X\r\n",
				(unsigned int) val_min, (unsigned int) val_max,
				(unsigned int) umbral_auto,
				(unsigned int) Xil_In32(VDMA_BASE + VDMA_S2MM_SR));
		if (modo_spyder) {
			enviar_debug_spyder(umbral_auto, y_curva);
			modo_spyder = 0;
		}
		return;
	}

	y_filtrada[0] = y_curva[0];
	y_filtrada[N_PUNTOS_CURVA - 1U] = y_curva[N_PUNTOS_CURVA - 1U];
	for (k = 1U; k < N_PUNTOS_CURVA - 1U; k++) {
		y_filtrada[k] = mediana3(y_curva[k - 1U], y_curva[k], y_curva[k + 1U]);
	}

	int y_min_c = (int) CAM_H;
	int y_max_c = 0;
	for (k = 0U; k < N_PUNTOS_CURVA; k++) {
		if (y_filtrada[k] < y_min_c)
			y_min_c = y_filtrada[k];
		if (y_filtrada[k] > y_max_c)
			y_max_c = y_filtrada[k];
	}

	int rango_y = y_max_c - y_min_c;
	if (rango_y < 10)
		rango_y = 10;

	for (k = 0U; k < N_PUNTOS_CURVA; k++) {
		int norm =
				CAM_INVERTIR_Y ?
						((y_max_c - y_filtrada[k]) * 4095) / rango_y :
						((y_filtrada[k] - y_min_c) * 4095) / rango_y;
		if (norm < 0)
			norm = 0;
		if (norm > 4095)
			norm = 4095;
		onda_norm[k] = norm;
	}

	Xil_Out32(DAC_AXI_BASE + REG_START, 0);

	for (i = 0U; i < (u32) N_SAMPLES; i++) {
		u32 pos_curva = (i * N_PUNTOS_CURVA) / (u32) N_SAMPLES;
		u32 pos_sig =
				(pos_curva + 1U < N_PUNTOS_CURVA) ?
						(pos_curva + 1U) : (N_PUNTOS_CURVA - 1U);
		u32 frac_num = (i * N_PUNTOS_CURVA) % (u32) N_SAMPLES;

		int v0 = onda_norm[pos_curva];
		int v1 = onda_norm[pos_sig];
		int v_interp = v0 + ((v1 - v0) * (int) frac_num) / N_SAMPLES;

		int centrado = v_interp - 2048;
		int escalado = 2048 + (centrado * amplitud) / 16;
		u32 muestra;

		if (escalado < 0)
			escalado = 0;
		if (escalado > 4095)
			escalado = 4095;
		muestra = ((u32) escalado) & 0x0FFFU;

		Xil_Out32(DAC_AXI_BASE + REG_ADDR, i);
		Xil_Out32(DAC_AXI_BASE + REG_DATA, muestra);
		Xil_Out32(DAC_AXI_BASE + REG_WREN, 1);
		Xil_Out32(DAC_AXI_BASE + REG_WREN, 0);
	}

	Xil_Out32(DAC_AXI_BASE + REG_START, 1);
	Xil_Out32(DAC_AXI_BASE + REG_START, 0);

	set_rgb_led(0U, 1U, 0U); /* Destello verde = captura OK */
	usleep(250000);
	set_rgb_led(0U, 0U, 0U);
	leds_barra_amplitud();

	dac_aplicado = 1;
	pintar_menu();
	xil_printf(
			"\r\n[OK] Onda capturada (%u/%u col) | Brillo Min=%u Max=%u Umbral=%u\r\n",
			(unsigned int) puntos_validos, (unsigned int) N_PUNTOS_CURVA,
			(unsigned int) val_min, (unsigned int) val_max,
			(unsigned int) umbral_auto);
	pintar_preview_ascii(onda_norm);

	if (modo_spyder) {
		enviar_debug_spyder(umbral_auto, y_filtrada);
		modo_spyder = 0;
	}
}

void pintar_menu(void) {
	char barra_amp[17];
	int k;
	u32 vpp_mv;
	u32 sw = leer_switches4();

	for (k = 0; k < 16; k++) {
		barra_amp[k] = (k < amplitud) ? '#' : '-';
	}
	barra_amp[16] = '\0';

	vpp_mv = (3300U * (u32) amplitud) / 16U;

	xil_printf("\033[2J\033[H");
	xil_printf("======================================================\r\n");
	xil_printf("       SISTEMA DAC / ADC - MANDO SNES O TECLADO       \r\n");
	xil_printf("======================================================\r\n");
	xil_printf(" Mando SNES : Cruceta = navegar/ajustar | A = aplicar \r\n");
	xil_printf("              START   = leer ADC        | X = FIR HW  \r\n");
	xil_printf("              Y       = Camara -> DAC                \r\n");
	xil_printf(" Teclado PC : W/S = subir/bajar | A/D = cambiar       \r\n");
	xil_printf("              Enter = aplicar   | M = ADC | F = FIR   \r\n");
	xil_printf("              C     = Camara -> DAC | V = Spyder DBG  \r\n");
	xil_printf("              J     = Juegos y Extras                 \r\n");
	xil_printf(
			" Switches   : SW1-0 = Onda | SW3-2 = Frecuencia       \r\n\r\n");

	xil_printf(" %s 1. Forma de onda : %s\r\n", (opcion_sel == 0) ? "->" : "  ",
			nombres_onda[forma_onda]);
	xil_printf(" %s 2. Amplitud      : [%s] %2d/16 (~%u.%02u Vpp)\r\n",
			(opcion_sel == 1) ? "->" : "  ", barra_amp, amplitud,
			vpp_mv / 1000U, (vpp_mv % 1000U) / 10U);
	xil_printf(" %s 3. Frecuencia    : x%d (~%d Hz)\r\n",
			(opcion_sel == 2) ? "->" : "  ", freq_factor, freq_factor * 42);
	xil_printf(" %s 4. Leer medidas  : (Pulsa A, START o tecla M)\r\n",
			(opcion_sel == 3) ? "->" : "  ");
	xil_printf(" %s 5. Filtro FIR HW : ADC -> DAC (Pulsa A, X o tecla F)\r\n",
			(opcion_sel == 4) ? "->" : "  ");
	xil_printf(" %s 6. Camara papel  : Leer trazo -> DAC (Y o tecla C)\r\n",
			(opcion_sel == 5) ? "->" : "  ");
	xil_printf(" %s 7. Juegos/Extras : Piano, Snake, Naves (tecla J)\r\n",
			(opcion_sel == 6) ? "->" : "  ");
	xil_printf("------------------------------------------------------\r\n");
	xil_printf(" Estado DAC: %s | SW[3..0]: %u%u%u%u\r\n",
			dac_aplicado ? "[ACTIVO]" : "[PENDIENTE - Pulsa A/Enter]",
			(unsigned int) ((sw >> 3) & 1U), (unsigned int) ((sw >> 2) & 1U),
			(unsigned int) ((sw >> 1) & 1U), (unsigned int) (sw & 1U));
}

void aplicar_parametros_dac(void) {
	u32 i;
	u32 muestra;
	int crudo;
	int centrado;
	int escalado;

	Xil_Out32(DAC_AXI_BASE + REG_START, 0);

	for (i = 0; i < N_SAMPLES; i++) {
		u32 fase = ((i * (u32) freq_factor * 256U) / N_SAMPLES) & 0xFFU;

		if (forma_onda == 0) {
			crudo = (int) SINE_LUT[fase];
		} else if (forma_onda == 1) {
			crudo = (fase < 128U) ? 4095 : 0;
		} else if (forma_onda == 2) {
			if (fase < 128U) {
				crudo = (int) (fase * 32U);
			} else {
				crudo = (int) ((255U - fase) * 32U);
			}
		} else {
			crudo = (int) (fase * 16U);
		}

		centrado = crudo - 2048;
		escalado = 2048 + (centrado * amplitud) / 16;
		if (escalado < 0)
			escalado = 0;
		if (escalado > 4095)
			escalado = 4095;

		muestra = ((u32) escalado) & 0x0FFFU;

		Xil_Out32(DAC_AXI_BASE + REG_ADDR, i);
		Xil_Out32(DAC_AXI_BASE + REG_DATA, muestra);
		Xil_Out32(DAC_AXI_BASE + REG_WREN, 1);
		Xil_Out32(DAC_AXI_BASE + REG_WREN, 0);
	}

	Xil_Out32(DAC_AXI_BASE + REG_START, 1);
	Xil_Out32(DAC_AXI_BASE + REG_START, 0);

	dac_aplicado = 1;
	leds_barra_amplitud();
	pintar_menu();
	xil_printf("\r\n[OK] Onda %s activa (Amp=%d/16, Frec=~%d Hz).\r\n",
			nombres_onda[forma_onda], amplitud, freq_factor * 42);
}

void leer_medidas_adc(void) {
	u32 i;
	u32 timeout = 5000000U;
	u32 min_val = 4095U;
	u32 max_val = 0U;
	u64 suma_abs = 0ULL;
	u32 cruces_subida = 0U;
	u32 estado_alto = 0U;
	u32 primer_cruce = 0U;
	u32 ultimo_cruce = 0U;
	u32 reg_estado;
	u32 hw_proc;
	u32 mav_final;
	u32 freq_final = 0U;
	u32 min_mv;
	u32 max_mv;
	char min_bin[13];
	char max_bin[13];

	Xil_Out32(ADC_AXI_BASE + ADC_REG_START, ADC_CMD_STOP);
	usleep(10);
	Xil_Out32(ADC_AXI_BASE + ADC_REG_START, ADC_CMD_RAW);

	do {
		reg_estado = Xil_In32(ADC_AXI_BASE + ADC_REG_FULL);
		timeout--;
	} while (((reg_estado & 0x1U) == 0U) && (timeout > 0U));

	if (timeout == 0U) {
		Xil_Out32(ADC_AXI_BASE + ADC_REG_START, ADC_CMD_STOP);
		pintar_menu();
		xil_printf("\r\n[ERROR] Timeout esperando FULL del ADC.\r\n");
		return;
	}

	usleep(50);
	reg_estado = Xil_In32(ADC_AXI_BASE + ADC_REG_FULL);
	hw_proc = (reg_estado >> 1) & 0x1U;

	for (i = 0; i < N_SAMPLES; i++) {
		Xil_Out32(ADC_AXI_BASE + ADC_REG_ADDR_RD, i);
		u32 val = Xil_In32(ADC_AXI_BASE + ADC_REG_DATA_RD) & 0x0FFFU;

		if (val < min_val)
			min_val = val;
		if (val > max_val)
			max_val = val;

		if (hw_proc == 0U) {
			int diff = (int) val - 2048;
			suma_abs += (u32) ((diff < 0) ? -diff : diff);

			if (i == 0U) {
				estado_alto = (val >= 2048U) ? 1U : 0U;
			} else {
				if (estado_alto == 0U && val > UMBRAL_ALTO) {
					estado_alto = 1U;
					if (cruces_subida == 0U)
						primer_cruce = i;
					ultimo_cruce = i;
					cruces_subida++;
				} else if (estado_alto == 1U && val < UMBRAL_BAJO) {
					estado_alto = 0U;
				}
			}
		}
	}

	if (hw_proc == 1U) {
		mav_final = (reg_estado >> 16) & 0x0FFFU;
		freq_final = (Xil_In32(ADC_AXI_BASE + ADC_REG_DATA_RD) >> 12)
				& 0x000FFFFFU;
	} else {
		mav_final = (u32) (suma_abs / N_SAMPLES);
		if (mav_final >= 25U && cruces_subida > 1U
				&& ultimo_cruce > primer_cruce) {
			freq_final = ((cruces_subida - 1U) * ADC_FS_HZ)
					/ (ultimo_cruce - primer_cruce);
		}
	}

	min_mv = (min_val * 3300U) / 4095U;
	max_mv = (max_val * 3300U) / 4095U;
	a_binario12(min_val, min_bin);
	a_binario12(max_val, max_bin);

	Xil_Out32(ADC_AXI_BASE + ADC_REG_START, ADC_CMD_STOP);

	pintar_menu();
	xil_printf("\r\n[MEDIDAS ADC - %s]\r\n",
			hw_proc ? "Hardware VHDL" : "Software");
	xil_printf(" Min       : %4u | 0b%s | %u.%03u V\r\n", min_val, min_bin,
			min_mv / 1000U, min_mv % 1000U);
	xil_printf(" Max       : %4u | 0b%s | %u.%03u V\r\n", max_val, max_bin,
			max_mv / 1000U, max_mv % 1000U);
	xil_printf(" MAV       : %u\r\n", mav_final);
	xil_printf(" Frecuencia: %u Hz\r\n", freq_final);
}

void aplicar_fir_adc_a_dac(void) {
	u32 i;
	u32 timeout = 5000000U;
	u32 reg_estado;

	Xil_Out32(ADC_AXI_BASE + ADC_REG_START, ADC_CMD_STOP);
	usleep(10);
	Xil_Out32(ADC_AXI_BASE + ADC_REG_START, ADC_CMD_FIR_HW);

	do {
		reg_estado = Xil_In32(ADC_AXI_BASE + ADC_REG_FULL);
		timeout--;
	} while (((reg_estado & 0x1U) == 0U) && (timeout > 0U));

	if (timeout == 0U) {
		Xil_Out32(ADC_AXI_BASE + ADC_REG_START, ADC_CMD_STOP);
		pintar_menu();
		xil_printf("\r\n[ERROR] Timeout esperando FULL del ADC.\r\n");
		return;
	}

	Xil_Out32(DAC_AXI_BASE + REG_START, 0);

	for (i = 0; i < N_SAMPLES; i++) {
		Xil_Out32(ADC_AXI_BASE + ADC_REG_ADDR_RD, i);
		u32 val_fir = Xil_In32(ADC_AXI_BASE + ADC_REG_DATA_RD) & 0x0FFFU;

		Xil_Out32(DAC_AXI_BASE + REG_ADDR, i);
		Xil_Out32(DAC_AXI_BASE + REG_DATA, val_fir);
		Xil_Out32(DAC_AXI_BASE + REG_WREN, 1);
		Xil_Out32(DAC_AXI_BASE + REG_WREN, 0);
	}

	Xil_Out32(ADC_AXI_BASE + ADC_REG_START, ADC_CMD_STOP);

	Xil_Out32(DAC_AXI_BASE + REG_START, 1);
	Xil_Out32(DAC_AXI_BASE + REG_START, 0);

	dac_aplicado = 1;
	pintar_menu();
	xil_printf(
			"\r\n[OK] FIR Hardware VHDL (N=63, fc=5000 Hz) aplicado al DAC.\r\n");
}

int main(void) {
	u32 btn_actual = 0U;
	u32 btn_ant = 0U;
	u32 flanco = 0U;
	u32 zybo_btn_act = 0U;
	u32 zybo_btn_ant = 0U;
	u32 zybo_btn_flanco = 0U;
	u32 snake_ticks = 0U;
	u32 naves_ticks = 0U;

	init_platform();
	init_gpio_ps();
	set_rgb_led(0U, 0U, 0U);
	set_leds4(0U);
	xil_printf("\r\n[BOOT] Iniciando sistema DAC/ADC + Camara + Extras...\r\n");

	inicializar_camara();
	aplicar_parametros_dac();

	btn_ant = Xil_In32(GPIO_SNES_BASE) & 0x0FFFU;
	sw_menu_ant = leer_switches4();
	zybo_btn_ant = leer_botones4();

	while (1) {
		u8 tecla = 0U;
		int hay_tecla = 0;

		btn_actual = Xil_In32(GPIO_SNES_BASE) & 0x0FFFU;
		flanco = btn_actual & (~btn_ant);
		btn_ant = btn_actual;

		zybo_btn_act = leer_botones4();
		zybo_btn_flanco = zybo_btn_act & (~zybo_btn_ant);
		zybo_btn_ant = zybo_btn_act;

		if (XUartPs_IsReceiveData(STDIN_BASEADDRESS)) {
			tecla = XUartPs_RecvByte(STDIN_BASEADDRESS);
			hay_tecla = 1;
			rng_seed ^= ((u32) tecla << 5) + 17U;
		}

		/* BTN3: Reset logico suave global (detiene ADC y vuelve al estado inicial del DAC) */
		if (zybo_btn_flanco & 0x08U) {
			Xil_Out32(ADC_AXI_BASE + ADC_REG_START, ADC_CMD_STOP);
			estado_app = EST_MENU_PRINCIPAL;
			opcion_sel = 0;
			combo_idx = 0;
			forma_onda = 0;
			amplitud = 16;
			freq_factor = 2;
			modo_spyder = 0;
			sw_menu_ant = leer_switches4();
			set_rgb_led(0U, 0U, 0U);
			aplicar_parametros_dac();
			usleep(20000);
			continue;
		}

		/* ========== ESTADO 1: SUBMENU JUEGOS Y EXTRAS ========== */
		if (estado_app == EST_MENU_EXTRAS) {
			u32 dir_pulsada = 0U;
			int total_ext = secreto_desb ? 4 : 3;

			if (hay_tecla) {
				if (tecla == 'q' || tecla == 'Q' || tecla == 27U) {
					estado_app = EST_MENU_PRINCIPAL;
					combo_idx = 0;
					sw_menu_ant = leer_switches4();
					leds_barra_amplitud();
					pintar_menu();
					usleep(20000);
					continue;
				} else if (tecla == 'w' || tecla == 'W')
					flanco |= BTN_UP;
				else if (tecla == 's' || tecla == 'S')
					flanco |= BTN_DOWN;
				else if (tecla == 'a' || tecla == 'A')
					flanco |= BTN_LEFT;
				else if (tecla == 'd' || tecla == 'D')
					flanco |= BTN_RIGHT;
				else if (tecla == '\r' || tecla == '\n' || tecla == ' ')
					flanco |= BTN_A;
				else if (tecla == '1') {
					extras_sel = 0;
					flanco |= BTN_A;
				} else if (tecla == '2') {
					extras_sel = 1;
					flanco |= BTN_A;
				} else if (tecla == '3') {
					extras_sel = 2;
					flanco |= BTN_A;
				} else if (tecla == '4' && secreto_desb) {
					extras_sel = 3;
					flanco |= BTN_A;
				}
			}

			if (flanco & BTN_UP)
				dir_pulsada = BTN_UP;
			else if (flanco & BTN_DOWN)
				dir_pulsada = BTN_DOWN;
			else if (flanco & BTN_LEFT)
				dir_pulsada = BTN_LEFT;
			else if (flanco & BTN_RIGHT)
				dir_pulsada = BTN_RIGHT;

			if (dir_pulsada != 0U) {
				if (dir_pulsada == COMBO_SECRETO[combo_idx]) {
					combo_idx++;
					if (combo_idx >= COMBO_LEN) {
						combo_idx = 0;
						entrar_modo_secreto();
						usleep(20000);
						continue;
					}
				} else {
					combo_idx = (dir_pulsada == COMBO_SECRETO[0]) ? 1 : 0;
				}
			}

			if (flanco & BTN_SELECT) {
				estado_app = EST_MENU_PRINCIPAL;
				combo_idx = 0;
				sw_menu_ant = leer_switches4();
				leds_barra_amplitud();
				pintar_menu();
			} else if (flanco & BTN_UP) {
				extras_sel = (extras_sel - 1 + total_ext) % total_ext;
				pintar_menu_extras();
			} else if (flanco & BTN_DOWN) {
				extras_sel = (extras_sel + 1) % total_ext;
				pintar_menu_extras();
			} else if (flanco & BTN_A) {
				if (extras_sel == 0) {
					estado_app = EST_PIANO;
					tocar_nota_piano(nota_actual);
				} else if (extras_sel == 1) {
					estado_app = EST_SNAKE;
					snake_ticks = 0U;
					iniciar_snake();
				} else if (extras_sel == 2) {
					estado_app = EST_NAVES;
					naves_ticks = 0U;
					iniciar_naves();
				} else if (extras_sel == 3 && secreto_desb) {
					entrar_modo_secreto();
				}
			}

			usleep(20000);
			continue;
		}

		/* ========== ESTADO 2: MODO PIANO ========== */
		if (estado_app == EST_PIANO) {
			if (hay_tecla) {
				if (tecla == 'q' || tecla == 'Q' || tecla == 27U) {
					estado_app = EST_MENU_EXTRAS;
					set_rgb_led(0U, 0U, 0U);
					set_leds4(0U);
					pintar_menu_extras();
				} else if (tecla >= '1' && tecla <= '8')
					tocar_nota_piano((int) (tecla - '1'));
				else if (tecla == 'z' || tecla == 'Z')
					tocar_nota_piano(0);
				else if (tecla == 'x' || tecla == 'X')
					tocar_nota_piano(1);
				else if (tecla == 'c' || tecla == 'C')
					tocar_nota_piano(2);
				else if (tecla == 'v' || tecla == 'V')
					tocar_nota_piano(3);
				else if (tecla == 'b' || tecla == 'B')
					tocar_nota_piano(4);
				else if (tecla == 'n' || tecla == 'N')
					tocar_nota_piano(5);
				else if (tecla == 'm' || tecla == 'M')
					tocar_nota_piano(6);
				else if (tecla == ',')
					tocar_nota_piano(7);
				else if (tecla == 'd' || tecla == 'D' || tecla == '+')
					tocar_nota_piano((nota_actual + 1) % NUM_TECLAS_PIANO);
				else if (tecla == 'a' || tecla == 'A' || tecla == '-')
					tocar_nota_piano(
							(nota_actual - 1 + NUM_TECLAS_PIANO)
									% NUM_TECLAS_PIANO);
			}

			if (flanco != 0U) {
				if ((flanco & BTN_SELECT) || (flanco & BTN_START)) {
					estado_app = EST_MENU_EXTRAS;
					set_rgb_led(0U, 0U, 0U);
					set_leds4(0U);
					pintar_menu_extras();
				} else if (flanco & BTN_B)
					tocar_nota_piano(0);
				else if (flanco & BTN_Y)
					tocar_nota_piano(1);
				else if (flanco & BTN_A)
					tocar_nota_piano(2);
				else if (flanco & BTN_X)
					tocar_nota_piano(3);
				else if (flanco & BTN_L)
					tocar_nota_piano(4);
				else if (flanco & BTN_R)
					tocar_nota_piano(5);
				else if (flanco & BTN_UP)
					tocar_nota_piano((nota_actual + 1) % NUM_TECLAS_PIANO);
				else if (flanco & BTN_DOWN)
					tocar_nota_piano(
							(nota_actual - 1 + NUM_TECLAS_PIANO)
									% NUM_TECLAS_PIANO);
			}

			usleep(20000);
			continue;
		}

		/* ========== ESTADO 3: JUEGO SNAKE ========== */
		if (estado_app == EST_SNAKE) {
			if (hay_tecla) {
				if (tecla == 'q' || tecla == 'Q' || tecla == 27U) {
					estado_app = EST_MENU_EXTRAS;
					set_rgb_led(0U, 0U, 0U);
					set_leds4(0U);
					pintar_menu_extras();
					usleep(20000);
					continue;
				} else if (tecla == 'w' || tecla == 'W')
					flanco |= BTN_UP;
				else if (tecla == 's' || tecla == 'S')
					flanco |= BTN_DOWN;
				else if (tecla == 'a' || tecla == 'A')
					flanco |= BTN_LEFT;
				else if (tecla == 'd' || tecla == 'D')
					flanco |= BTN_RIGHT;
				else if (tecla == 'p' || tecla == 'P')
					flanco |= BTN_START;
				else if (tecla == '\r' || tecla == '\n' || tecla == ' ')
					flanco |= BTN_A;
			}

			if (flanco & BTN_SELECT) {
				estado_app = EST_MENU_EXTRAS;
				set_rgb_led(0U, 0U, 0U);
				set_leds4(0U);
				pintar_menu_extras();
				usleep(20000);
				continue;
			}

			if (flanco & BTN_START) {
				snake_pausa = !snake_pausa;
				pintar_snake(0);
			}
			if (snake_over && (flanco & BTN_A)) {
				iniciar_snake();
			}
			if ((flanco & BTN_UP) && snake_dy != 1) {
				snake_dx = 0;
				snake_dy = -1;
			}
			if ((flanco & BTN_DOWN) && snake_dy != -1) {
				snake_dx = 0;
				snake_dy = 1;
			}
			if ((flanco & BTN_LEFT) && snake_dx != 1) {
				snake_dx = -1;
				snake_dy = 0;
			}
			if ((flanco & BTN_RIGHT) && snake_dx != -1) {
				snake_dx = 1;
				snake_dy = 0;
			}

			u32 sw_vel = leer_switches4() & 0x03U;
			u32 periodo = 10U - (sw_vel * 2U);
			snake_ticks++;
			if (snake_ticks >= periodo) {
				snake_ticks = 0U;
				paso_snake();
			}

			usleep(20000);
			continue;
		}

		/* ========== ESTADO 5: JUEGO NAVES SNES (12 BOTONES) ========== */
		if (estado_app == EST_NAVES) {
			if (hay_tecla) {
				if (tecla == 'q' || tecla == 'Q' || tecla == 27U) {
					estado_app = EST_MENU_EXTRAS;
					set_rgb_led(0U, 0U, 0U);
					set_leds4(0U);
					pintar_menu_extras();
					usleep(20000);
					continue;
				} else if (tecla == 'w' || tecla == 'W')
					flanco |= BTN_UP;
				else if (tecla == 's' || tecla == 'S')
					flanco |= BTN_DOWN;
				else if (tecla == 'a' || tecla == 'A')
					flanco |= BTN_LEFT;
				else if (tecla == 'd' || tecla == 'D')
					flanco |= BTN_RIGHT;
				else if (tecla == ' ' || tecla == 'j' || tecla == 'J')
					flanco |= BTN_A;
				else if (tecla == 'k' || tecla == 'K')
					flanco |= BTN_B;
				else if (tecla == 'u' || tecla == 'U')
					flanco |= BTN_X;
				else if (tecla == 'i' || tecla == 'I')
					flanco |= BTN_Y;
				else if (tecla == 'z' || tecla == 'Z')
					flanco |= BTN_L;
				else if (tecla == 'c' || tecla == 'C')
					flanco |= BTN_R;
				else if (tecla == 'p' || tecla == 'P')
					flanco |= BTN_START;
			}

			if (flanco & BTN_SELECT) {
				estado_app = EST_MENU_EXTRAS;
				set_rgb_led(0U, 0U, 0U);
				set_leds4(0U);
				pintar_menu_extras();
				usleep(20000);
				continue;
			}

			if (flanco & BTN_START) {
				if (nave_over) {
					iniciar_naves();
				} else {
					nave_pausa = !nave_pausa;
					pintar_naves(0);
				}
			}

			if (nave_over && (flanco & BTN_A)) {
				iniciar_naves();
			}

			if (!nave_over && !nave_pausa) {
				if ((flanco & BTN_UP) && nave_y > 1)
					nave_y--;
				if ((flanco & BTN_DOWN) && nave_y < NAVE_H - 1)
					nave_y++;
				if ((flanco & BTN_LEFT) && nave_x > 0)
					nave_x--;
				if ((flanco & BTN_RIGHT) && nave_x < NAVE_W - 1)
					nave_x++;

				if (flanco & BTN_L) {
					nave_x -= 3;
					if (nave_x < 0)
						nave_x = 0;
				}
				if (flanco & BTN_R) {
					nave_x += 3;
					if (nave_x >= NAVE_W)
						nave_x = NAVE_W - 1;
				}

				if (flanco & BTN_A) {
					naves_disparar(nave_x, nave_y - 1);
				}
				if (flanco & BTN_B) {
					naves_disparar(nave_x - 1, nave_y - 1);
					naves_disparar(nave_x + 1, nave_y - 1);
				}

				if ((flanco & BTN_X) && nave_cd_esc == 0) {
					nave_escudo = 25;
					nave_cd_esc = 60;
					set_rgb_led(0U, 1U, 1U);
				}

				if ((flanco & BTN_Y) && nave_bombas > 0) {
					int k;
					nave_bombas--;
					set_rgb_led(1U, 1U, 0U);
					for (k = 0; k < MAX_ENEM; k++) {
						if (enem_act[k]) {
							enem_act[k] = 0;
							nave_score++;
						}
					}
				}
			}

			naves_ticks++;
			if ((naves_ticks % 4U) == 0U) {
				paso_naves(naves_ticks / 4U);
			}

			usleep(20000);
			continue;
		}

		/* ========== ESTADO 4: MODO SECRETO ========== */
		if (estado_app == EST_SECRETO) {
			u32 sw_act = leer_switches4();

			if (hay_tecla) {
				if (tecla == 'q' || tecla == 'Q' || tecla == 27U)
					flanco |= BTN_SELECT;
				else if (tecla == ' ' || tecla == '\r' || tecla == '\n')
					flanco |= BTN_A;
			}

			if ((flanco & BTN_SELECT) || (flanco & BTN_START)) {
				estado_app = EST_MENU_EXTRAS;
				set_rgb_led(0U, 0U, 0U);
				set_leds4(0U);
				pintar_menu_extras();
				usleep(20000);
				continue;
			}

			if (flanco & BTN_A) {
				secreto_disco = !secreto_disco;
				sw_anterior = 0xFFU;
			}

			if (sw_act != sw_anterior) {
				u16 dac_v = (u16) ((sw_act * 4095U) / 15U);
				sw_anterior = sw_act;
				set_leds4(sw_act);
				dac_set_dc(dac_v);
				pintar_secreto(sw_act, dac_v);
			}

			secreto_tick++;
			if (secreto_disco && (secreto_tick % 10U == 0U)) {
				u32 c = (secreto_tick / 10U) % 7U + 1U;
				set_rgb_led((u8) (c & 1U), (u8) ((c >> 1) & 1U),
						(u8) ((c >> 2) & 1U));
			}

			usleep(20000);
			continue;
		}

		/* ========== ESTADO 0: MENU PRINCIPAL ========== */
		{
			u32 sw_act = leer_switches4();
			if (sw_act != sw_menu_ant) {
				static const int tabla_freq[4] = { 1, 2, 4, 8 };
				sw_menu_ant = sw_act;
				forma_onda = (int) (sw_act & 0x03U);
				freq_factor = tabla_freq[(sw_act >> 2) & 0x03U];
				set_leds4(sw_act);
				usleep(120000);
				aplicar_parametros_dac();
			}
		}

		/* Pulsadores fisicos Zybo: BTN0=ADC, BTN1=Camara, BTN2=Ciclar onda */
		if (zybo_btn_flanco & 0x01U)
			flanco |= BTN_START;
		if (zybo_btn_flanco & 0x02U) {
			modo_spyder = 1;
			flanco |= BTN_Y;
		}
		if (zybo_btn_flanco & 0x04U) {
			forma_onda = (forma_onda + 1) % 4;
			aplicar_parametros_dac();
		}

		if (hay_tecla) {
			if (tecla == 'w' || tecla == 'W')
				flanco |= BTN_UP;
			else if (tecla == 's' || tecla == 'S')
				flanco |= BTN_DOWN;
			else if (tecla == 'a' || tecla == 'A' || tecla == '-')
				flanco |= BTN_LEFT;
			else if (tecla == 'd' || tecla == 'D' || tecla == '+')
				flanco |= BTN_RIGHT;
			else if (tecla == '\r' || tecla == '\n' || tecla == ' ')
				flanco |= BTN_A;
			else if (tecla == 'm' || tecla == 'M')
				flanco |= BTN_START;
			else if (tecla == 'f' || tecla == 'F')
				flanco |= BTN_X;
			else if (tecla == 'c' || tecla == 'C')
				flanco |= BTN_Y;
			else if (tecla == 'v' || tecla == 'V') {
				modo_spyder = 1;
				flanco |= BTN_Y;
			} else if (tecla == 'j' || tecla == 'J') {
				estado_app = EST_MENU_EXTRAS;
				combo_idx = 0;
				set_leds4(0U);
				pintar_menu_extras();
				continue;
			} else if (tecla >= '1' && tecla <= '7') {
				opcion_sel = (int) (tecla - '1');
				pintar_menu();
			}
		}

		if (flanco != 0U) {
			if (flanco & BTN_UP) {
				opcion_sel = (opcion_sel - 1 + NUM_OPCIONES) % NUM_OPCIONES;
				pintar_menu();
			} else if (flanco & BTN_DOWN) {
				opcion_sel = (opcion_sel + 1) % NUM_OPCIONES;
				pintar_menu();
			} else if (flanco & BTN_RIGHT) {
				if (opcion_sel == 0) {
					forma_onda = (forma_onda + 1) % 4;
					dac_aplicado = 0;
				}
				if (opcion_sel == 1 && amplitud < 16) {
					amplitud++;
					dac_aplicado = 0;
					leds_barra_amplitud();
				}
				if (opcion_sel == 2 && freq_factor < 8) {
					freq_factor *= 2;
					dac_aplicado = 0;
				}
				pintar_menu();
			} else if (flanco & BTN_LEFT) {
				if (opcion_sel == 0) {
					forma_onda = (forma_onda + 3) % 4;
					dac_aplicado = 0;
				}
				if (opcion_sel == 1 && amplitud > 1) {
					amplitud--;
					dac_aplicado = 0;
					leds_barra_amplitud();
				}
				if (opcion_sel == 2 && freq_factor > 1) {
					freq_factor /= 2;
					dac_aplicado = 0;
				}
				pintar_menu();
			} else if (flanco & BTN_A) {
				if (opcion_sel == 3) {
					leer_medidas_adc();
				} else if (opcion_sel == 4) {
					aplicar_fir_adc_a_dac();
				} else if (opcion_sel == 5) {
					modo_spyder = 1;
					capturar_onda_camara_a_dac();
				} else if (opcion_sel == 6) {
					estado_app = EST_MENU_EXTRAS;
					combo_idx = 0;
					set_leds4(0U);
					pintar_menu_extras();
					continue;
				} else {
					aplicar_parametros_dac();
				}
			} else if (flanco & BTN_START) {
				leer_medidas_adc();
			} else if (flanco & BTN_X) {
				aplicar_fir_adc_a_dac();
			} else if (flanco & BTN_Y) {
				modo_spyder = 1;
				capturar_onda_camara_a_dac();
			}
		}

		usleep(20000);
	}

	cleanup_platform();
	return 0;
}
