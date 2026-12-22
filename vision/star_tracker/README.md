# Reconocimiento de Constelaciones para Star Trackers

Sistema de visión artificial y aprendizaje automático para la detección de estrellas y el reconocimiento automático de constelaciones, orientado a la determinación de actitud en nanosatélites (CubeSats) de bajo coste sin cobertura GPS.

Proyecto desarrollado en el **Grado en Ingeniería Electrónica Industrial y Automática** — Escuela Superior de Ciencias Experimentales y Tecnología (ESCET), **Universidad Rey Juan Carlos (URJC)**.

<!-- Si subes el póster en PNG a esta carpeta, descomenta la línea siguiente para mostrarlo en portada -->
<!-- ![Póster del proyecto](./poster_star_tracker.png) -->

## Objetivo

Diseñar un algoritmo capaz de identificar patrones estelares de forma robusta frente a interferencias visuales causadas por objetos no estelares (como planetas o satélites), manteniendo invarianza ante rotaciones y cambios de escala.

## Conjuntos de datos

Se evaluaron **6 constelaciones**: Casiopea, Cruz del Sur, Escorpio, Leo, Orión y Osa Mayor.

- **Hipparcos (entrenamiento y prueba):** 300 imágenes sintéticas limpias (50 por clase), divididas de forma estratificada en 70 % entrenamiento (210) y 30 % prueba (90) con semilla aleatoria `42`. Sobre el conjunto de entrenamiento se generaron 8 copias aumentadas por imagen con rotaciones aleatorias (`0°–360°`), escalado afín (`0,9–1,1`) y ruido gaussiano aditivo ($\sigma \in [2, 10]$ niveles de gris).
- **Yale Bright Star Catalog (BSC5 — validación externa):** 300 imágenes con interferencias planetarias simuladas, reservadas exclusivamente para evaluación.

## Metodología

1. **Preprocesado:**
   - Conversión a escala de grises y filtrado gaussiano (`5×5`, $\sigma = 1$).
   - Umbralización robusta basada en el fondo para evitar que objetos muy brillantes oculten estrellas:
     $$T = \max(\tau_{\min},\; \tilde{I}_{bg} + 6\hat{\sigma}_{MAD}), \quad \tau_{\min} = 40$$
   - Filtrado por área (`2–50 px`) para descartar ruido puntual y cuerpos grandes no estelares.

2. **Extracción de características:**
   - Cálculo de centroides ponderados por luminosidad mediante momentos ($M_{00}$, $M_{10}$, $M_{01}$) tras restar la mediana del fondo.
   - Selección de las $K = 5$ estrellas más brillantes.
   - Construcción de un **vector geométrico invariante de 40 rasgos**: 10 distancias euclídeas normalizadas respecto a la distancia máxima + 30 ángulos internos normalizados (de los 10 triángulos posibles), ordenados de menor a mayor.

3. **Clasificación y visualización:**
   - Estandarización previa con `StandardScaler`.
   - **Perceptrón Multicapa (MLP)** con dos capas ocultas de `64` y `32` neuronas (máximo `2000` iteraciones, semilla `42`), entrenado únicamente con imágenes limpias y guardado en `modelo_constelaciones.pkl`. Si se detectan menos de 5 estrellas, la escena se marca como no identificada.
   - Representación visual del patrón seleccionado mediante un **Árbol de Expansión Mínima (MST)** que conecta los 5 centroides principales.

## Resultados

| Conjunto de prueba | Aciertos | Exactitud (%) |
| :--- | :---: | :---: |
| Hipparcos (original, sin interferencias) | 85 / 90 | **94,44** |
| Yale BSC5 — `0°` (con interferencias y filtro) | 270 / 300 | **90,00** |
| Yale BSC5 — `45°`, `135°`, `270°` | 270 / 300 | 90,00 |
| Yale BSC5 — `90°`, `180°`, `225°`, `315°` | 269 / 300 | 89,67 |
| Yale BSC5 — `0°` (sin filtrado por área) | — | **24,00** |

- **Robustez a rotaciones:** variación máxima de **0,33 puntos porcentuales** entre `0°` y `315°`.
- **Impacto del filtrado por área:** al desactivarlo, la exactitud cae del `90,00 %` al `24 %`.
- **Rendimiento por clase (Yale `0°`):** mayor tasa de acierto en **Casiopea (`96 %`)** y menor en **Orión (`84 %`)**, con confusiones puntuales hacia Cruz del Sur y Escorpio.

## Limitaciones y trabajo futuro

- Validación actual basada en imágenes sintéticas y limitada a 6 constelaciones.
- Próximos pasos: probar con capturas reales, ampliar el catálogo de constelaciones y evaluar el tiempo de cómputo y el consumo de recursos para su ejecución en un nanosatélite.

## Documentación y archivos

- `ProyectoConstelaciones.pdf` — Informe técnico completo.
- `poster_star_tracker.png` — Póster resumen del proyecto.
- *(Añade aquí tus scripts o carpeta de código si los subes al repositorio).*

## Autores

- Rosa Adela Villalta Tene
- Verónica Sevillano Rivera
- Mario Burriño de la Encarnación
- Marco Antonio Amodeo Galán
