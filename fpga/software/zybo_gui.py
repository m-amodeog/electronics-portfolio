"""
=================================================================================
- Company:        Universidad Rey Juan Carlos
- Engineers:      Marco Antonio Amodeo Galan, Bryan Edgardo Marroquin Pizarro
- Create Date:    10/12/2026
- Module Name:    zybo_gui.py - Interfaz Grafica de Control y Diagnostico
- Project Name:   Sistema de Adquisicion y Generacion de Senales (Zybo Z7-10)
- Target Board:   Digilent Zybo Z7-10 (xc7z010clg400-1) via UART (115200 baudios)

- Description:
    Aplicacion de escritorio en Python para controlar y monitorizar la Zybo Z7-10
    por puerto serie. Permite enviar comandos a la aplicacion bare-metal de Vitis,
    visualizar en tiempo real las medidas del ADC (Min, Max, MAV y Frecuencia),
    recibir tramas binarias DBG1 (imagen 160x90 RAW8 + curva de 256 puntos) de la
    camara IMX219 para superponer el trazo detectado y mostrar menus o juegos
    (Piano, Snake, Naves y Modo Secreto) con doble buffer sin parpadeos.

- Dependencies:
    re, threading, tkinter, numpy, pyserial (serial), matplotlib
=================================================================================
"""
import re
import threading
import tkinter as tk
from tkinter import ttk, scrolledtext
import numpy as np
import serial
import serial.tools.list_ports
from matplotlib.figure import Figure
from matplotlib.backends.backend_tkagg import FigureCanvasTkAgg

# ================= CONFIGURACION ESTETICA =================
BG_DARK   = "#121417"
BG_CARD   = "#1C2026"
FG_TEXT   = "#E6EDF3"
ACCENT    = "#00E5A0"
ACCENT_2  = "#00B8FF"
WARN      = "#FFB020"
DANGER    = "#FF5555"

ANSI_RE = re.compile(r'\x1B(?:[@-Z\\-_]|\[[0-?]*[ -/]*[@-~])')
CONSOLE_LINES = 23

class ZyboGUI:
    def __init__(self, root):
        self.root = root
        self.root.title("Zybo Z7-10 | Panel de Control DAC / ADC / IMX219")
        self.root.geometry("1180x740")
        self.root.configure(bg=BG_DARK)

        self.ser = None
        self.running = False
        self.rx_buf = bytearray()
        self.text_acc = ""
        self.dbg_notified = False

        # Doble buffer para evitar parpadeo/vibracion en juegos y menus
        self.frame_mode = False
        self.frame_buf = ""
        self.last_frame_text = ""
        self.flush_job = None

        self._build_ui()
        self._refresh_ports()

        # Captura global de teclado en toda la ventana
        self.root.bind_all("<KeyPress>", self._on_key_press)

    def _build_ui(self):
        # ---------- BARRA SUPERIOR COMPACTA ----------
        top = tk.Frame(self.root, bg=BG_CARD, pady=5, padx=12)
        top.pack(fill=tk.X)

        tk.Label(top, text="ZYBO Z7-10  //  CONTROL CENTER", bg=BG_CARD, fg=ACCENT,
                 font=("Consolas", 13, "bold")).pack(side=tk.LEFT)

        self.lbl_status = tk.Label(top, text="● DESCONECTADO", bg=BG_CARD, fg=DANGER,
                                   font=("Consolas", 10, "bold"))
        self.lbl_status.pack(side=tk.RIGHT, padx=10)

        self.btn_conn = tk.Button(top, text="Conectar", bg=ACCENT, fg="#000000",
                                  font=("Segoe UI", 9, "bold"), relief=tk.FLAT,
                                  padx=12, takefocus=0, command=self.toggle_connection)
        self.btn_conn.pack(side=tk.RIGHT, padx=5)

        self.cmb_port = ttk.Combobox(top, width=10, state="readonly", takefocus=0)
        self.cmb_port.pack(side=tk.RIGHT, padx=5)

        tk.Button(top, text="↻", bg="#2D333B", fg=FG_TEXT, relief=tk.FLAT,
                  takefocus=0, command=self._refresh_ports).pack(side=tk.RIGHT, padx=2)

        # ---------- CONTENEDOR PRINCIPAL ----------
        main = tk.Frame(self.root, bg=BG_DARK, padx=10, pady=6)
        main.pack(fill=tk.BOTH, expand=True)

        # Columna Izquierda: Controles
        left = tk.Frame(main, bg=BG_DARK, width=310)
        left.pack(side=tk.LEFT, fill=tk.Y, padx=(0, 10))
        left.pack_propagate(False)

        # Bloque DAC
        self._card_title(left, "GENERADOR DAC (MENÚ)")
        f_dac = tk.Frame(left, bg=BG_CARD, padx=10, pady=8)
        f_dac.pack(fill=tk.X, pady=(0, 8))

        self._make_btn(f_dac, "1. Seleccionar Onda",     lambda: self.send("1"), "#2D333B").pack(fill=tk.X, pady=2)
        self._make_btn(f_dac, "2. Seleccionar Amplitud", lambda: self.send("2"), "#2D333B").pack(fill=tk.X, pady=2)
        self._make_btn(f_dac, "3. Seleccionar Frec.",    lambda: self.send("3"), "#2D333B").pack(fill=tk.X, pady=2)

        row_adj = tk.Frame(f_dac, bg=BG_CARD)
        row_adj.pack(fill=tk.X, pady=5)
        self._make_btn(row_adj, "◀  Menos (A)", lambda: self.send("a"), "#3B4252").pack(side=tk.LEFT, expand=True, fill=tk.X, padx=(0, 3))
        self._make_btn(row_adj, "Más (D)  ▶",   lambda: self.send("d"), "#3B4252").pack(side=tk.RIGHT, expand=True, fill=tk.X, padx=(3, 0))

        self._make_btn(f_dac, "✓ APLICAR AL DAC (Enter)", lambda: self.send("\r"), ACCENT, "#000000").pack(fill=tk.X, pady=(3, 0))

        # Bloque Acciones Hardware
        self._card_title(left, "ADQUISICIÓN Y PROCESADO HW")
        f_hw = tk.Frame(left, bg=BG_CARD, padx=10, pady=8)
        f_hw.pack(fill=tk.X, pady=(0, 8))

        self._make_btn(f_hw, "📊 Leer Medidas ADC (M)",          lambda: self.send("m"), ACCENT_2, "#000000").pack(fill=tk.X, pady=3)
        self._make_btn(f_hw, "⚡ Aplicar Filtro FIR HW (F)",     lambda: self.send("f"), WARN, "#000000").pack(fill=tk.X, pady=3)
        self._make_btn(f_hw, "📷 Cámara -> DAC + Ver Curva (V)", lambda: self.send("v"), "#A371F7", "#000000").pack(fill=tk.X, pady=3)

        # Bloque Extras / Piano rápido
        self._card_title(left, "EXTRAS / PIANO RÁPIDO")
        f_ext = tk.Frame(left, bg=BG_CARD, padx=10, pady=8)
        f_ext.pack(fill=tk.X)

        row_ext = tk.Frame(f_ext, bg=BG_CARD)
        row_ext.pack(fill=tk.X, pady=2)
        self._make_btn(row_ext, "Juegos/Extras (J)", lambda: self.send("j"), "#2D333B").pack(side=tk.LEFT, expand=True, fill=tk.X, padx=(0, 3))
        self._make_btn(row_ext, "Volver (Q)",        lambda: self.send("q"), "#4C2828").pack(side=tk.RIGHT, expand=True, fill=tk.X, padx=(3, 0))

        # Columna Derecha: Barra KPI horizontal + Visor Cámara + Terminal/Juegos
        right = tk.Frame(main, bg=BG_DARK)
        right.pack(side=tk.RIGHT, fill=tk.BOTH, expand=True)

        # Barra KPI compacta en horizontal
        kpi_frame = tk.Frame(right, bg=BG_DARK)
        kpi_frame.pack(fill=tk.X, pady=(0, 5))

        self.kpi_min  = self._make_kpi(kpi_frame, "MIN:",  "-- V")
        self.kpi_max  = self._make_kpi(kpi_frame, "MAX:",  "-- V")
        self.kpi_mav  = self._make_kpi(kpi_frame, "MAV:",  "--")
        self.kpi_freq = self._make_kpi(kpi_frame, "FREC:", "-- Hz")

        # Visor de Cámara Matplotlib
        cam_card = tk.Frame(right, bg=BG_CARD, padx=4, pady=4)
        cam_card.pack(fill=tk.BOTH, expand=True, pady=(0, 5))

        self.fig = Figure(figsize=(6, 2.4), dpi=100, facecolor=BG_CARD)
        self.fig.subplots_adjust(left=0.06, right=0.98, top=0.90, bottom=0.11)
        self.ax = self.fig.add_subplot(111)
        self.ax.set_facecolor("#0D1117")
        self.ax.set_title("Visor Cámara IMX219 (Pulsa 'Cámara -> DAC + Ver Curva' o tecla V)", color=FG_TEXT, fontsize=10)
        self.ax.tick_params(colors="#8B949E", labelsize=8)
        self.canvas = FigureCanvasTkAgg(self.fig, master=cam_card)
        self.canvas.get_tk_widget().pack(fill=tk.BOTH, expand=True)

        # Consola Serie / Pantalla de Juegos (23 líneas para ver el menú entero y los juegos sin scroll)
        self.txt_log = scrolledtext.ScrolledText(
            right, height=CONSOLE_LINES, bg="#0D1117", fg=ACCENT, insertbackground=FG_TEXT,
            font=("Consolas", 8), relief=tk.FLAT, state=tk.DISABLED
        )
        self.txt_log.pack(fill=tk.X, expand=False)

    def _card_title(self, parent, text):
        tk.Label(parent, text=text, bg=BG_DARK, fg="#8B949E",
                 font=("Segoe UI", 8, "bold"), anchor="w").pack(fill=tk.X, pady=(0, 3))

    def _make_btn(self, parent, text, cmd, bg, fg=FG_TEXT):
        return tk.Button(parent, text=text, command=cmd, bg=bg, fg=fg,
                         font=("Segoe UI", 9, "bold"), relief=tk.FLAT, pady=5,
                         cursor="hand2", takefocus=0)

    def _make_kpi(self, parent, title, init_val):
        box = tk.Frame(parent, bg=BG_CARD, padx=10, pady=4)
        box.pack(side=tk.LEFT, fill=tk.X, expand=True, padx=2)
        tk.Label(box, text=title, bg=BG_CARD, fg="#8B949E", font=("Segoe UI", 8, "bold")).pack(side=tk.LEFT, padx=(0, 6))
        lbl = tk.Label(box, text=init_val, bg=BG_CARD, fg=ACCENT_2, font=("Consolas", 11, "bold"))
        lbl.pack(side=tk.LEFT)
        return lbl

    def _on_key_press(self, event):
        if not (self.ser and self.ser.is_open):
            return

        special_map = {
            "Return": "\r",
            "KP_Enter": "\r",
            "Escape": "\x1b",
            "space": " ",
            "Up": "w",
            "Down": "s",
            "Left": "a",
            "Right": "d",
        }

        if event.keysym in special_map:
            self.send(special_map[event.keysym])
            return "break"

        if event.char and len(event.char) == 1 and 32 <= ord(event.char) <= 126:
            self.send(event.char)
            return "break"

    def _refresh_ports(self):
        ports = [p.device for p in serial.tools.list_ports.comports()]
        self.cmb_port["values"] = ports
        if "COM6" in ports:
            self.cmb_port.set("COM6")
        elif ports:
            self.cmb_port.set(ports[0])

    def toggle_connection(self):
        if self.ser and self.ser.is_open:
            self.running = False
            self.ser.close()
            self.lbl_status.config(text="● DESCONECTADO", fg=DANGER)
            self.btn_conn.config(text="Conectar", bg=ACCENT)
            return

        port = self.cmb_port.get()
        if not port:
            return
        try:
            self.ser = serial.Serial(port, 115200, timeout=0.005)
            try:
                self.ser.set_buffer_size(rx_size=65536, tx_size=4096)
            except Exception:
                pass
            self.ser.reset_input_buffer()
            self.rx_buf.clear()
            self.text_acc = ""
            self.dbg_notified = False
            self.frame_mode = False
            self.frame_buf = ""
            self.last_frame_text = ""
            self.running = True
            self.lbl_status.config(text=f"● CONECTADO ({port})", fg=ACCENT)
            self.btn_conn.config(text="Desconectar", bg=DANGER)
            self.root.focus_force()
            threading.Thread(target=self._read_loop, daemon=True).start()
            self._log(f"[GUI] Conectado a {port} @ 115200 baudios.\n")
        except Exception as e:
            self._log(f"[ERROR] No se pudo abrir {port}: {e}\n")

    def send(self, text):
        if self.ser and self.ser.is_open:
            try:
                self.ser.write(text.encode("latin-1", errors="ignore"))
            except Exception as e:
                self._log(f"[ERROR TX] {e}\n")

    def _read_loop(self):
        DBG_HEADER = b"DBG1"
        DBG_PAYLOAD = 1 + (160 * 90) + (256 * 2)  # 14913 bytes
        PROTECTED_SEQS = (DBG_HEADER, b"\x1b[2J", b"\x1b[H")

        while self.running and self.ser and self.ser.is_open:
            try:
                data = self.ser.read(4096)
                if not data:
                    continue
                self.rx_buf.extend(data)

                while True:
                    idx = self.rx_buf.find(DBG_HEADER)
                    if idx != -1:
                        if idx > 0:
                            chunk = bytes(self.rx_buf[:idx])
                            del self.rx_buf[:idx]
                            self.root.after(0, self._handle_text, chunk)

                        if not self.dbg_notified:
                            self.dbg_notified = True
                            self.root.after(0, self._log, "[GUI] Recibiendo imagen de cámara (DBG1)...\n")

                        if len(self.rx_buf) < 4 + DBG_PAYLOAD:
                            break

                        payload = bytes(self.rx_buf[4:4 + DBG_PAYLOAD])
                        del self.rx_buf[:4 + DBG_PAYLOAD]
                        self.dbg_notified = False
                        self.root.after(0, self._handle_camera_frame, payload)
                    else:
                        # No partir DBG1 ni codigos ANSI (\x1b[H, \x1b[2J) entre lecturas
                        keep = 0
                        for seq in PROTECTED_SEQS:
                            for k in range(len(seq) - 1, 0, -1):
                                if self.rx_buf.endswith(seq[:k]):
                                    if k > keep:
                                        keep = k
                                    break
                        if len(self.rx_buf) > keep:
                            end = len(self.rx_buf) - keep
                            chunk = bytes(self.rx_buf[:end])
                            del self.rx_buf[:end]
                            self.root.after(0, self._handle_text, chunk)
                        break
            except Exception as e:
                if self.running:
                    self.root.after(0, self._log, f"\n[ERROR RX] {e}\n")
                break

    def _paint_frame(self, content):
        text = content.strip("\n")
        if not text or text == self.last_frame_text:
            return
        self.last_frame_text = text

        self.txt_log.config(state=tk.NORMAL)
        self.txt_log.replace("1.0", tk.END, text)
        if text.count("\n") + 1 > CONSOLE_LINES:
            self.txt_log.yview_moveto(1.0)
        else:
            self.txt_log.yview_moveto(0.0)
        self.txt_log.config(state=tk.DISABLED)

    def _flush_frame(self):
        self.flush_job = None
        if not self.frame_mode:
            return
        self.frame_mode = False
        content = self.frame_buf
        self.frame_buf = ""
        self._paint_frame(content)

    def _handle_text(self, raw_bytes):
        raw_txt = raw_bytes.decode("latin-1", errors="ignore")

        if "\x1b[H" in raw_txt or "\x1b[2J" in raw_txt:
            idx_h = raw_txt.rfind("\x1b[H")
            idx_j = raw_txt.rfind("\x1b[2J")
            cut = max(idx_h, idx_j)

            # Si ya habia un fotograma previo acumulado, lo pintamos al instante
            if self.frame_mode and self.frame_buf.strip():
                prev_tail = ANSI_RE.sub("", raw_txt[:cut]).replace("\r", "")
                self._paint_frame(self.frame_buf + prev_tail)

            clean = ANSI_RE.sub("", raw_txt[cut:]).replace("\r", "")
            self.frame_mode = True
            self.frame_buf = clean
            if self.flush_job is not None:
                self.root.after_cancel(self.flush_job)
            self.flush_job = self.root.after(40, self._flush_frame)
            txt_for_kpi = clean
        elif self.frame_mode:
            clean = ANSI_RE.sub("", raw_txt).replace("\r", "")
            self.frame_buf += clean
            if self.flush_job is not None:
                self.root.after_cancel(self.flush_job)
            self.flush_job = self.root.after(40, self._flush_frame)
            txt_for_kpi = clean
        else:
            clean = ANSI_RE.sub("", raw_txt).replace("\r", "")
            if not clean:
                return
            self._log(clean)
            txt_for_kpi = clean

        self.text_acc = (self.text_acc + txt_for_kpi)[-600:]

        m_min  = re.findall(r"Min\s*:\s*\d+\s*\|\s*0b[01]+\s*\|\s*([\d.]+ V)", self.text_acc)
        m_max  = re.findall(r"Max\s*:\s*\d+\s*\|\s*0b[01]+\s*\|\s*([\d.]+ V)", self.text_acc)
        m_mav  = re.findall(r"MAV\s*:\s*(\d+)", self.text_acc)
        m_freq = re.findall(r"Frecuencia\s*:\s*(\d+ Hz)", self.text_acc)

        if m_min:  self.kpi_min.config(text=m_min[-1])
        if m_max:  self.kpi_max.config(text=m_max[-1])
        if m_mav:  self.kpi_mav.config(text=m_mav[-1])
        if m_freq: self.kpi_freq.config(text=m_freq[-1])

    def _handle_camera_frame(self, payload):
        umbral = payload[0]
        img = np.frombuffer(payload[1:1 + 14400], dtype=np.uint8).reshape((90, 160))
        curva_y = np.frombuffer(payload[1 + 14400:], dtype=np.uint16)

        x_ini = 160.0 * 0.22
        x_fin = 160.0 * 0.85
        xs = np.linspace(x_ini, x_fin, 256)
        ys = curva_y / 8.0

        self.ax.clear()
        self.ax.imshow(img, cmap="gray", vmin=0, vmax=255, aspect="auto")
        self.ax.plot(xs, ys, color="#FF3366", linewidth=2.0, label="Trazo detectado")
        self.ax.set_title(f"IMX219 Captura Real | Umbral Auto = {umbral}", color=ACCENT, fontsize=10)
        self.ax.legend(loc="upper right", facecolor=BG_CARD, edgecolor="#30363D", labelcolor=FG_TEXT, fontsize=8)
        self.ax.tick_params(colors="#8B949E", labelsize=8)
        self.fig.subplots_adjust(left=0.06, right=0.98, top=0.90, bottom=0.11)
        self.canvas.draw()
        self._log(f"\n[GUI] Imagen de cámara recibida y dibujada (umbral={umbral}).\n")

    def _log(self, msg):
        self.last_frame_text = ""
        self.txt_log.config(state=tk.NORMAL)
        self.txt_log.insert(tk.END, msg)
        self.txt_log.see(tk.END)
        self.txt_log.config(state=tk.DISABLED)

if __name__ == "__main__":
    root = tk.Tk()
    app = ZyboGUI(root)
    root.mainloop()