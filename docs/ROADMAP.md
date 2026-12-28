# Rules for the AI updating this file

- Update only when the user asks. Never on your own.
- Table content in Spanish, plain words; these rules stay English, terse.
- Sources, in order: `docs/STATUS.md`, tail of `patches/recipe-20261126/README.md` (private per-boot log), topic owner doc. Evidence only; unknown = `—`. Never invent boots or times. Never ✅ from "driver loaded" or "image built".
- Keep sections and columns. Bump `Actualizado`.
- `Principal`: roadmap blocks. `Aparcado`: working solution exists, better one not pursued. `Sin investigar`: no working solution. `Descartado`: below tables, bullets, one-line reason.
- Parked list excludes security-forbidden items (see `AGENTS.md`).
- Only the user discards or removes items. Unsure about an item → ask.
- Never re-propose anything under `Descartado`.
- Finished item → move to `Principal` as ✅.
- Public repo: no names, emails, serials, MACs, IPs.

---

# Roadmap garnet: Windows 11 en Redmi Note 13 Pro 5G

Actualizado: 2026-12-28 · Detalle técnico: `docs/STATUS.md`

## Principal

| Bloque | Pasos | Arranques | Tiempo | Estado | Pendiente | Esfuerzo / probabilidad |
|---|---|---|---|---|---|---|
| Imagen limpia y receta mínima | 1–2 | G1–G5, G80 | ~4 h | ✅ Hecho; imagen limpia con BT y Wi-Fi: G80; imagen verificada actual: G107 (receta pública) | — | Bajo / alta |
| Núcleos (4+4, PPTT) | 3 | G7 | ~1 h | ✅ Hecho | — | — |
| RAM reservada | 4 | G8, G8b, G100 | ~2 h | ✅ 512 MB de MTE y 252 MB más recuperados; Windows ve 6 953 MB (G107) | El resto, aparcado | — |
| Apagado, reinicio, suspensión | 5 | — | ~1 h | ✅ Hecho | — | — |
| Pantalla y rotación | 6 | — | ~1 h | ✅ Hecho | Ver aparcados | — |
| Táctil (Ft3683Touch 1.0.16.2) | 7 | G28–G48 | días | ✅ Pruebas P1–P7 e inactividad OK | — | Bajo / alta |
| Botones volumen y encendido | 7 | G44–G48 | días | ✅ Los tres (pin `0xC1` + parche `qcpmic7280`) | — | — |
| Batería, carga y VBUS | 7 | G57–G59 | días | ✅ ADSP cargado por UEFI; hub sin alimentación OK | — | — |
| BT nativo | 7 | G60a–G65 | días | ✅ 3 Mbaud, PAN y SSH, reposo probado; BDADDR confirmado en Android | — | Bajo / alta |
| Wi-Fi nativo | 7 | G66–G82 | — | ✅ Hecho en G80, verificado en G82 (`qcwlan` .4407): retraso de ~120 s corregido con parche, MAC real, BDF de garnet, conexión 5 GHz ~124 Mbps, suspensión y reconexión OK, punto de acceso probado brevemente (usuario); tiempo de arranque y estabilidad confirmados (2026-12-10) | — | Medio / alta |
| Host USB en UEFI y hubs externos | — | G83–G108 | días | ✅ Driver xHCI de código abierto (G89); arreglos de hub del PR #1 y seguimientos, ajuste de PHY HS (G97/G98); hub externo Sitecom OK (G97); hub o adaptador conectado con el menú ya abierto: fallo intermitente resuelto (G106/G107); Windows arranca solo con el adaptador USB-C a USB (G108) | Sin probar en el hub Sitecom desde G98 | Medio / alta |
| GPU acelerada | 7 | G85–G109 | semanas–meses | ⏳ En curso: driver WDDM propio; programas Vulkan, Direct3D 11 y Direct3D 12 sobre la GPU en Windows 25H2 (2026-12-24). **Objetivo final: escritorio acelerado y DirectX nativo, o lo más cercano posible** | Resistencia OK (1000 envíos seguidos, 2026-12-23); primer triángulo exacto fuera de pantalla y primera aplicación Direct3D 11 en ventana, con DXVK junto a la aplicación (2026-12-23); driver WDDM cargado, cubo Direct3D 11 a unos 305 fps (2026-12-24); primer programa con el Direct3D 11 del propio Windows sobre la GPU (2026-12-24); los programas normales de Windows usan la GPU sin caídas y Windows se recupera si la GPU se cuelga (2026-12-24); el escritorio se muestra con nuestro driver y se recupera de un cuelgue de la GPU (2026-12-24); **primera versión estable del driver con pantalla (0.0.38.0): resuelto el cuelgue del escritorio y el pantallazo al apagar la pantalla (2026-12-25); versión estable actual: 0.0.90.0, con el escritorio fluido a 60, 90 y 120 Hz y Direct3D 12 para todos los programas ARM64**; Windows la carga sola al arrancar; se activa y actualiza sin reiniciar. En una [prueba de Direct3D 11 sin ventana](informes/GPU_DISPLAY.md#picture), la 0.0.90.0 procesó un 68,5 % más de fotogramas en 30 s que la 0.0.89.0 al reducir las copias de pantalla | Muy alto / baja |
| Colores y luz nocturna | — | — | — | ✅ Windows reconoce la pantalla y la luz nocturna funciona, calculada por la GPU (0.0.38.0, 2026-12-25) | — | — |
| Brillo ajustable | — | — | — | ✅ El control de brillo de Windows funciona, del mínimo cómodo al máximo normal (0.0.41.0, 2026-12-25). Sin brillo extra, a propósito | — | — |
| 90 y 120 Hz | — | — | — | ✅ Se eligen desde Windows, que recuerda la elección; prueba completa correcta (0.0.47.0, 2026-12-25) | — | — |
| Driver de pantalla según la documentación | — | — | — | ✅ Correcciones hechas y prueba completa correcta (0.0.47.0, 2026-12-25) | — | — |
| El driver se carga solo al arrancar | — | — | — | ✅ También se para, arranca y actualiza sin reiniciar. Versión estable actual: 0.0.90.0 (2026-12-28), arranque en frío correcto a 120 Hz | — | — |
| Resoluciones más bajas (1080×2400 y 720×1600) | — | — | — | ✅ Funcionan a 60, 90 y 120 Hz, con el toque bien alineado (0.0.62.0, 2026-12-25) | — | — |
| OpenGL y D3D12 para todos los programas | — | — | — | ✅ OpenGL y Vulkan (0.0.62.0, 2026-12-25) y Direct3D 12 en nivel 11_0 (0.0.74.0, 2026-12-27), instalados con el driver para programas ARM64; 566 de 632 pruebas sin fallos. OpenGL 4.6 desde la 0.0.87.0 (2026-12-28) | Huecos pequeños. Shader model 6.5, VRS y view instancing: ✅ 0.0.78.0; `ExecuteIndirect`: ✅ 0.0.83.0 | Medio / media |
| Imagen directa a pantalla | — | — | — | ⏳ En curso: la pantalla ya puede alternar entre dos imágenes en memoria (0.0.67.0, 2026-12-26) | Verificar la paginación y que la imagen permanezca en memoria mientras se muestra. Eliminar la copia de unos 3,7 ms a resolución nativa sin luz nocturna | Alto / media |
| VSync por hardware | — | — | — | Pendiente tras la imagen directa | Sincronizar cada fotograma con la interrupción de la pantalla. Validar 60, 90 y 120 Hz y mantener el temporizador de respaldo | — |
| Rendimiento bajo carga | — | — | — | [Medido](informes/GPU_DISPLAY.md#picture) (2026-12-28): la ventana mostró 111,9 FPS sin carga y 85,9 FPS con carga gráfica intensiva (−23,3 %; mediana de cinco pruebas por condición a 120 Hz) | Repetir tras la imagen directa y el VSync por hardware. Determinar si hace falta interrumpir antes los trabajos largos de la GPU | Alto / — |
| Frecuencias dinámicas | — | — | — | Hoy se solicitan 345 MHz. La revisión de la variante de 500 MHz encontró cuatro fallos | Corregirlos y garantizar que la frecuencia pueda bajar ante un fallo del controlador de energía antes de subir por pasos hasta 734 MHz | Medio / media |
| Funciones adicionales de Direct3D | — | — | — | Direct3D 11 y 12 se mantienen en el nivel 11_0 | Añadir funciones de niveles superiores de bajo coste y validar cada una antes de ofrecerla | — |
| Ahorro energético | — | — | — | Medido (2026-12-26): con el escritorio quieto la GPU casi no trabaja, pero nunca se apaga. Teléfono, disco y hub gastan unos 2,8 W; la diferencia entre 60 y 120 Hz está sin medir bien | Apagar la GPU entre tareas, como Android, y comprobar el ahorro en reposo | Alto / — |
| Vídeo, HDR y VRR | — | — | — | Pendiente | Comprobar la decodificación por hardware, la compatibilidad del panel con HDR y la frecuencia de refresco variable | — |
| Documentar y cerrar | 8 | 0 | ~1 h | ✅ Guía, índice y revisión antes de publicar | — | Bajo / alta |
| Publicación | 9 | G82 | ~1 día | ✅ v1 en GitHub (`garnet-woa`); UEFI reproducible (G82 = G80); serie actual = G107; kit de drivers Qualcomm sin binarios | Releases y PR a Project-Silicium (al final) | Bajo / alta |
| Lentitud y disco saturado | — | G82 | ~3 h | ✅ Defender desactivado del todo y actualizaciones en segundo plano cortadas; disco de cola 8–15 a ~0,15 con Wi-Fi | El culpable de los bloqueos de hasta 3 min era el pendrive; Windows ya funciona desde el SSD USB (25H2, 2026-12-22) | Bajo / alta |
| Simplificar drivers | — | G82 | — | ✅ GLINK como paquete normal sin tareas, 3 valores Wi-Fi en el INF (.4407), MAC desde el instalador, AMSSStats propio mínimo, qcipcc y qcpmic como paquete normal (25H2, 2026-12-22) | — | Medio / media |

## Aparcado: ya hay algo que funciona

| Mejora | Hoy | Objetivo | Esfuerzo | Notas |
|---|---|---|---|---|
| Programas x64 y x86 con la GPU | Aceleración en ARM64. Vulkan y OpenGL compilados para x64, sin probar en el teléfono. x86 sin empezar | Vulkan, Direct3D 11 y 12 y OpenGL en programas emulados, con las mismas funciones que en ARM64, sin garantizar juegos concretos ni su velocidad | Alto en ambos casos. **x64: 10–25 días-persona**. **x86: otros 10–30 días-persona después de x64** | **x64:** recompilar las bibliotecas del driver e instalarlas junto a las ARM64 (viabilidad media-alta). **x86:** bibliotecas de 32 bits y adaptación de estructuras y memoria; Direct3D 12 es el mayor riesgo (viabilidad media-baja). Confianza media-baja en las estimaciones de trabajo. El plazo depende de las pruebas en el teléfono y de los fallos que aparezcan |
| Frecuencia de CPU | Fija (grandes a 1 901 MHz) | Escalado por Windows (CPPC) | Alto | Se queda igual. Los pequeños admiten como máximo un 8,5 % más; los grandes ignoraron el cambio, no se sabe por qué |
| Más RAM | ~986 MB aún ocultos a Windows (252 MB ya recuperados en G107) | Recuperar ~233 MB más (489 con el bloque Kernel) | Medio | El usuario lo quiere más adelante (2026-12-24). Android usa esas zonas como RAM normal; sin probar en Windows; un bloque por imagen |
| Altavoces internos | Audio por BT | Ruta B: Windows maneja LPASS directo | Alto | No viable con lo que se sabe hoy; retomar solo si aparece documentación del chip |
| Velocidad BT | 3 Mbaud | 3,2 Mbaud y probar DMA | Medio | Falta reloj de 51,2 MHz; ganancia pequeña |
| BT con pantalla apagada | Latencia y algún timeout | Ajustar reposo IBS | Medio | Aceptado por ahora |
| Puerto USB tras reiniciar Windows cargando | El ADSP puede dejar el puerto USB bloqueado en el menú de la UEFI; la UEFI lo suelta a los ~2 s (G106/G107) | Que Windows apague bien el ADSP al reiniciar y deje el puerto listo | Medio-alto | El bloqueo aparece ya en la UEFI, así que no está demostrado que apagarlo bien desde Windows lo evite; primero, comprobar si ocurre sin venir de Windows. Mantener el arreglo de la UEFI. No es volver a la pila ADSP desde Windows (descartada) |
| Límite de carga | El ADSP carga al máximo | Límite configurable | Medio-alto | Alarga vida de la batería |
| Táctil más rápido | Bus a 1 MHz | 12 MHz | Bajo-medio | Ganancia sin demostrar |
| Energía de táctil y BT | La enciende la UEFI; miniPEP mínimo | Que la gestione Windows | Alto | Menos consumo |
| Windows nuevo en SSD USB | 25H2 en SSD USB, con todos los drivers (2026-12-22); el pendrive 23H2 queda de reserva | tiny11 (basado en 25H2) o 26H2 | Medio | No se prueba por ahora (usuario, 2026-12-23). tiny11 debería funcionar y la UEFI reconoce 26H2 (ambos por análisis, sin arrancar) |
| Firma de drivers | Modo test, sin Secure Boot | Firma de producción | Alto | Tiene coste |
| Arranque sin PC | `fastboot boot` desde el PC | Desde Android o recovery | Alto | Exige cambiar reglas (flashear o kexec) |
| Ajustes de prueba del Wi-Fi | 3 valores de registro de prueba (`enableSMMU=0`, `ClaimACForMSA0=0`, `enableFwVerValidation=0`) | Mantenerlos | — | Quitar cualquiera dejaría probablemente sin Wi-Fi (análisis del driver, sin probar uno a uno). Ya van en el INF (`qcwlan` .4407) |
| Recuperación del firmware Wi-Fi | Si el WPSS se cae, sin Wi-Fi hasta reiniciar | Reinicio automático del subsistema (SSR) | Alto | Prioridad baja; sin fallos vistos; riesgo de watchdog al probar |
| Dominio regulatorio Wi-Fi | Canales y potencia por defecto del firmware | Datos regulatorios de Xiaomi (`regdb_xiaomi.bin`, país ES) | Medio | Sin comprobar qué aplica hoy |
| Calibración del cristal Wi-Fi (DPP) | Calibración por defecto del firmware | Calibración de fábrica como en Android | Medio-alto | Prioridad baja; ganancia sin demostrar |
| Datos de la batería | Carga y estado correctos; el gasto instantáneo siempre marca 0 | Gasto, voltaje y temperatura reales | — | Estudiado (2026-12-26): falta una prueba de lectura de 5 minutos con batería |
| Consumo en reposo con Wi-Fi | Suspensión OK, consumo sin medir | Medir gasto y ajustar ahorro de energía | Bajo-medio | `powercfg /sleepstudy` |
| Rendimiento Wi-Fi | ~124 Mbps descarga, enlace 866 Mbps | Medir con iperf y subir si se puede | Bajo | Límite puede ser conexión, disco USB o CPU |
| Aviso de versión de firmware Wi-Fi | Evento 5006 en cada arranque, saltado con `enableFwVerValidation=0` | Entender el aviso o usar par driver/firmware coherente | Medio | Sin efecto visible |
| Puente SSH por ESP32 | Tarea desactivada (2026-12-10) | Reactivar solo en emergencia | Bajo | Comando en `docs/informes/ESP32C3_SSH_TUNNEL.md` |

## Sin investigar

| Tema | Estado | Esfuerzo |
|---|---|---|
| Windows 10 | Se cuelga en "Preparando" | Desconocido |
| Sensores, cámaras, módem | Sin ninguna vía funcional | Casi imposible |

## Descartado

No volver a proponer.

- **Brillo extra de la pantalla (HBM, por encima del máximo normal):** descartado por el usuario (2026-12-25).
- **Reposo C3 de CPU:** cuelgues a los 10–24 min.
- **Driver Verifier:** cuelga el arranque.
- **Filtro de palma en el táctil:** descartado por el usuario.
- **Despertar tocando la pantalla:** descartado (sin soporte de wake).
- **USB 3 y salida de vídeo (DP):** el puerto no lo soporta.
- **Altavoces ruta A (grafo ADSP propio):** demasiado esfuerzo.
- **Conexión PAN iniciada por Windows:** descartado por el usuario.
- **Cambio de cargador en caliente:** descartado por el usuario (queda la mitigación).
- **Reactivar la comprobación del disco C:** descartado por el usuario.
- **Sonda de tensión de carga G50 (`fv=0x83`):** el ADSP gestiona el cargador.
- **Pila ADSP desde Windows:** sin mejora sobre la carga por UEFI.
- **Wi-Fi con ath10k:** rechazado por el usuario.
- **Wi-Fi ruta G (pila stock con QcTrEE):** descartada de forma permanente.
