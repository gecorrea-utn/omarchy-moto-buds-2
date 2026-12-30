# Omarchy Moto Buds 2

Plugin de barra para **Moto Buds 2** en Omarchy. Muestra batería de los auriculares y el estuche, permite cambiar el modo de ruido, los presets del equalizador y conectar o desconectar el dispositivo.

## Características

- Batería separada de auricular izquierdo, derecho y estuche.
- Modos de cancelación: Desactivado, Transparencia, Adaptativo y Cancelación de ruido.
- Presets de equalizador: Balanced, Bass, Treble y Vocal.
- Indicador visual de la opción actualmente seleccionada.
- Conexión y desconexión desde el popup.
- Actualización periódica de batería y estado.

## Compatibilidad

Está diseñado y probado para:

- Omarchy con Quickshell.
- Moto Buds 2 conectados por Bluetooth.
- Linux con BlueZ y `bluetoothctl`.

Los controles propietarios usan el protocolo SPP de Motorola. Esta versión no utiliza ni modifica firmware.

## Instalación

```bash
mkdir -p ~/.config/omarchy/plugins
git clone https://github.com/gecorrea-utn/omarchy-moto-buds-2.git \
  ~/.config/omarchy/plugins/geronimopc.moto-buds
chmod +x ~/.config/omarchy/plugins/geronimopc.moto-buds/moto-buds-status.py
omarchy plugin validate ~/.config/omarchy/plugins/geronimopc.moto-buds
omarchy bar put geronimopc.moto-buds --section center
omarchy-shell shell reloadPlugins
```

La dirección Bluetooth se detecta automáticamente buscando un dispositivo cuyo nombre contenga `Moto Buds`.

## Uso

- **Clic izquierdo:** abre o cierra el panel.
- **Clic derecho:** conecta o desconecta el dispositivo.
- **Presets ANC/EQ:** selecciona una opción para enviarla al auricular.

El borde y el fondo del botón resaltan la opción que el dispositivo confirmó como activa.

## Desarrollo

Archivos principales:

- `manifest.json`: metadatos del plugin.
- `BarWidget.qml`: interfaz de barra y popup.
- `moto-buds-status.py`: consulta Bluetooth y escribe las opciones compatibles.
- `i18n/en.json`: textos localizables.

Validación y vista previa:

```bash
omarchy plugin validate ~/.config/omarchy/plugins/geronimopc.moto-buds
omarchy agent look plugin ~/.config/omarchy/plugins/geronimopc.moto-buds
omarchy-shell shell reloadPlugins
```

## Desinstalación

Primero quitarlo de la barra y luego eliminar el directorio:

```bash
omarchy bar remove geronimopc.moto-buds
rm -rf ~/.config/omarchy/plugins/geronimopc.moto-buds
omarchy-shell shell reloadPlugins
```

## Limitaciones

- Los presets disponibles pueden depender del modelo y firmware.
- Las variantes de funciones propietarias no se promueven como compatibles hasta que sean verificadas por lectura de estado.
- No se implementa actualización de firmware, reset de fábrica, apagado ni recuperación de seguridad.
