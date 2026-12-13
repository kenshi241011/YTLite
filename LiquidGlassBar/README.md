# LiquidGlassBar

Tweak que le da estilo Liquid Glass (iOS 26 o superior) a YouTube Plus. En iOS anteriores no cambia nada.

## Ajustes sin rearmar el IPA

La app lee `config.json` de este repositorio cada vez que se abre. Si editas ese archivo en GitHub,
el cambio se aplica **la siguiente vez que cierres y abras YouTube** (puede tardar unos 5 minutos en llegar).

| Clave | Qué hace |
|---|---|
| `enabled` | Apaga o enciende todo el tweak |
| `bar` | Barra inferior de vidrio |
| `nativeTabBar` | Usa la barra nativa de iOS 26 (la de las apps de Apple, con la animación líquida). En `false` vuelve a la cápsula propia |
| `nativeSideInset` | Margen a los lados de la barra nativa (puntos) |
| `tabTint` | Color de la pestaña elegida en hexadecimal (por ejemplo `"FF0033"` rojo YouTube) |
| `contentBehindBar` | Los videos pasan por detrás de la barra |
| `selectionBubble` | Burbuja de vidrio en la pestaña elegida |
| `shrinkOnScroll` | La barra se encoge al bajar |
| `topButtons` | Cápsula de vidrio en los botones de arriba |
| `miniPlayer` | Mini reproductor de vidrio |
| `sheets` | Menús de abajo (tres puntitos, compartir) de vidrio |
| `barSideInset` | Separación de la barra con los bordes (puntos) |
| `barVerticalInset` | Separación arriba y abajo de la barra |
| `bubbleInset` | Margen de la burbuja dentro de la barra |
| `shrinkScale` | Tamaño de la barra encogida (0.9 = 90 %) |
| `animationDuration` | Duración de las animaciones en segundos (sin rebote) |
| `scrollEdgeBlur` | Desenfoque automático de iOS 26 debajo de las listas (tapa la cápsula) |
| `debug` | Al abrir la app copia la estructura de la barra al portapapeles (para enviarla y ajustar el tweak) |

Si algo se ve mal, pon esa clave en `false` y vuelve a abrir la app.
Los cambios de código (no de estos valores) sí necesitan armar un IPA nuevo.
