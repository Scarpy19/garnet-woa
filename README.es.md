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

En G80 se observaron funcionando Wi-Fi, Bluetooth, batería y táctil con el
conjunto de controladores del proyecto. La aceleración GPU está pendiente y el
audio, aparcado. La estabilidad prolongada de Wi-Fi sigue sin confirmar.
Consulta [estado](docs/STATUS.md).

## Inicio rápido

Necesitas bootloader desbloqueado, PC Linux con herramientas de compilación y
`fastboot`, USB con Windows 11 23H2 ARM64 y un hub USB-C, preferiblemente
alimentado. Lee primero la [guía](docs/REPLICATION_GUIDE.md) y las
[instrucciones UEFI](uefi/README.md); faltan detalles de la preparación
original del USB.

```bash
./uefi/setup.sh /path/to/new-checkout
UEFI_PYTHON=/path/to/venv/bin/python ./uefi/build.sh /path/to/new-checkout
fastboot boot /path/to/new-checkout/Mu-garnet.img
```

Conecta el USB de Windows antes de arrancar y repite `fastboot boot` tras cada
reinicio. Instala los controladores propios según la guía. Consulta la
[kit Qualcomm](docs/DRIVER_KIT.md) (experimental, aún no instalable); no se distribuyen binarios Qualcomm.
Consulta el [README en inglés](README.md) para detalles y créditos.
Consulta también la sección de [preparación del USB de Windows](docs/REPLICATION_GUIDE.md#windows-usb).
