# PIN y fotografía desde Android

Validación local del 1 de diciembre de 2026, emulador PedidosYa API 33, API de validación en localhost:8080 y cuentas ficticias. F0-09a completada; F0-09 permanece abierta por las otras excepciones y la comprobación visual del PIN correcto después del bloqueo.

## Cambios

El repartidor puede tomar una fotografía o elegirla de la galería. Cancelar una selección conserva la evidencia previamente adjunta. El campo PIN aparece únicamente en estados que admiten su uso y desaparece al terminar la entrega. Se conserva el almacenamiento privado y la validación de propietario/tipo de imagen del backend.

## Recorrido observado

La compra, preparación, asignación y llegada/ruta se prepararon por API. El ingreso de QA24b, los intentos de PIN, la selección de imagen, su carga y la confirmación de entrega se ejecutaron desde la interfaz Android. La galería contenía una imagen sintética de un paquete, identificada expresamente como prueba sin entrega real.

| Pedido QA | Acciones Android | Resultado verificado |
|---|---|---|
| `2670b7c1-a3a5-4d67-8866-2b48089ca0a3` | Cinco confirmaciones de retiro con PIN incorrecto | Contador 1→5, estado `arrived`, mensaje de rechazo. Posteriormente cancelado por API para limpiar el escenario. |
| `dc4812e8-d519-4dda-ba37-25fb9cf6905f` | Cinco confirmaciones de entrega incorrectas y un sexto envío del mismo PIN | Contador 1→5 y después 5, estado `in_transit`; sin cierre anticipado. |
| Mismo segundo pedido | Vaciar PIN, adjuntar imagen desde galería y confirmar | Estado Android «Entregado», campo PIN y acciones de entrega ocultos. API: pedido `closed`, pago `captured`, 3256 unidades menores PEN, devolución cero. |

La evidencia final tiene ID `01a234d6-f3e6-791b-8e39-f25f8b288c88`. La consulta del cliente no devuelve PIN en el estado terminal. La consulta SQL final confirmó `delivered`, cinco intentos de entrega, evidencia persistida y cero comprobantes desbalanceados en el libro contable. El repartidor quedó no disponible y el preparador temporal se cerró. No se alteraron pedidos de ensayos anteriores.

Capturas: [retiro rechazado](android-pin-retiro-bloqueado-20261201.png), [entrega bloqueada](android-pin-entrega-bloqueado-20261201.png), [galería](android-galeria-entrega-20261201.png), [foto adjunta con PIN vacío](android-foto-adjunta-20261201.png) y [entrega terminada](android-entrega-fotografia-20261201.png).

## Regresión ejecutada

- 49 pruebas .NET aprobadas: integración MVP y arquitectura. Informe local `TestResults/delivery-pin-photo.trx`.
- 29 pruebas Flutter aprobadas y análisis sin observaciones. APK debug compilado e instalado en el emulador.
- Nuevas pruebas de integración para tarjeta y efectivo: el PIN correcto sigue bloqueado tras cinco fallos; una fotografía propia permite entregar, mientras una ajena o un PDF no; efectivo requiere confirmar cobro; repetir la misma operación no duplica la auditoría; cierre y contabilidad consistentes; documento legible por el cliente autorizado y oculto a terceros y al comercio.
- Nuevas pruebas Flutter: entrega con evidencia y sin PIN; cancelación del reemplazo conserva la fotografía adjunta; campo PIN oculto al terminar.

El sexto intento con PIN correcto se verificó mediante integración, no desde el emulador. La selección de cámara física, permisos, pérdida física de red y batería siguen en F4-01. Este ensayo usa tarjeta sandbox y no acredita cobro bancario real. No se da por cerrada la totalidad de F0-09.
