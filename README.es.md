[English](README.md) | Español

# Garnet Windows on ARM

Proyecto experimental para ejecutar Windows 11 23H2 ARM64 en el Xiaomi Redmi
Note 13 Pro 5G (`garnet`, SM7435) desde una unidad USB externa. UEFI
Mu-Silicium se carga en RAM mediante `fastboot boot`; nunca se flashea.

**Aviso:** sin garantía. El proyecto busca mantener Android intacto: no flashees
firmware ni escribas particiones Android, GPT, RPMB o variables UEFI
persistentes. Hay actividad UFS similar a la de fábrica; consulta el
[análisis de riesgos](docs/informes/NOUFS_WRITE_RISK.md). Desbloquear el
bootloader puede borrar datos. Haz copia de seguridad. Windows usa firma de
prueba para controladores, lo que reduce la seguridad.

## Estado

| Funciona | No funciona (todavía) |
|---|---|
| Escritorio, reinicio/apagado; la suspensión (Modern Standby, S0) entra y sale, con CPU limitada a WFI (sin estados C profundos) | Aceleración GPU (en curso) |
| 8 núcleos a frecuencia fija (grandes a 1,9 GHz) | Escalado de frecuencia (Android llega a 2,4 GHz) |
| Táctil, 10 puntos a la vez | Tocar para despertar con pantalla apagada — no previsto |
| Botones de encendido y volumen | Altavoces internos (el audio Bluetooth funciona) |
| Batería y carga | Control de brillo, 120 Hz |
| Bluetooth (incl. PAN) | Cámaras, sensores, módem — no previsto |
| Wi-Fi 2,4 y 5 GHz | Almacenamiento interno (UFS): sin driver de Windows; la UEFI solo lee firmware — no previsto (protege Android) |
| USB 2.0 (hub, almacenamiento, entrada) | Arrancar sin PC (`fastboot boot` cada vez) — no previsto (habría que flashear) |

Requiere los controladores correspondientes; la imagen sola no basta. Detalles:
[estado](docs/STATUS.md).

## Inicio rápido

Necesitas bootloader desbloqueado, PC Linux con herramientas de compilación y
`fastboot`, USB con Windows 11 23H2 ARM64 y un hub USB-C, preferiblemente
alimentado. Lee primero la [guía](docs/REPLICATION_GUIDE.md) y las
[instrucciones UEFI](uefi/README.md).

```bash
./uefi/setup.sh /path/to/new-checkout
UEFI_PYTHON=/path/to/venv/bin/python ./uefi/build.sh /path/to/new-checkout
fastboot boot /path/to/new-checkout/Mu-garnet.img
```

Conecta el USB de Windows antes de arrancar y repite `fastboot boot` tras cada
reinicio. Instala los controladores propios según la guía. Consulta el
[kit Qualcomm](docs/DRIVER_KIT.md) (instalación desde cero aún sin probar de principio a fin); no se distribuyen binarios Qualcomm.
Consulta el [README en inglés](README.md) para detalles y créditos.
Consulta también la sección de [preparación del USB de Windows](docs/REPLICATION_GUIDE.md#windows-usb).
