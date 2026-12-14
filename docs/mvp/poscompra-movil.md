# Poscompra móvil

Fecha: 13 de diciembre de 2026. Tareas MOB-16 a MOB-20. Entrada: Cliente → Pedidos → seleccionar pedido → Detalle, pago y valoración.

## Funciones

El detalle conserva los importes del pedido original, incluyendo adicionales y desglose financiero; no es un comprobante tributario. La consulta del pago usa el endpoint autorizado existente y muestra método, estado, importe, cobrado y reembolsado. Puede actualizarse sin depender de que cargue la valoración; un error retira el pago anterior para evitar mostrar datos como actuales.

La valoración usa estrellas separadas para restaurante y repartidor y comentario opcional de hasta 1000 caracteres. Solo se ofrece para pedidos entregados/cerrados cuando pudo comprobarse que no hay valoración. El nuevo GET `/orders/{id}/rating` exige ser propietario del pedido y devuelve tipo, comentario y fecha de la valoración guardada, o ausencia de valoración. Conserva el primer envío; no permite edición. La inserción concurrente genera una única auditoría. Si se pierde la respuesta del envío, se consulta el registro sin repetir automáticamente la mutación. Si no puede comprobarse, se bloquea el envío hasta actualizar.

Repetir pide confirmación explícita de reemplazo del carrito. Lee catálogo y valida disponibilidad, stock agregado entre variantes y reglas de adicionales; el backend vuelve a validar al guardar. No copia precios ni cupones antiguos. El regreso a cliente recupera el carrito persistido e invalida cotización e intención de checkout, incluso tras volver atrás desde una respuesta incierta. Si no puede leerse el carrito se bloquea el cálculo/pago hasta recuperarlo. Se debe volver a comprobar dirección, cobertura y total antes de comprar. La repetición no crea un pedido ni cobra.

## Verificación

- `flutter analyze` y `flutter test` desde `clients/mobile`.
- Pruebas de interfaz simulada en `order_aftercare_test.dart`: importes originales, reembolso parcial, estrellas obligatorias, lectura tras respuesta perdida, valoración de solo lectura, fallo independiente del pago/valoración, confirmación/cancelación del reemplazo, stock insuficiente y cambio de carrito incierto.
- Integración en `MobileAftercareTests.cs`: lectura por HTTP, aislamiento de propietario, primer envío inmutable, validación 1–5 y auditoría única ante concurrencia.
- Suite MVP y arquitectura: `dotnet test tests/Delivery.Tests/Delivery.Tests.csproj --filter "FullyQualifiedName~MvpIntegrationTests|FullyQualifiedName~Architecture"`. Reporte local: `TestResults/mobile-aftercare.trx`.
- APK de emulador: `.artifacts/mobile/Delivery-emulator-aftercare-debug.apk`, generado mediante `scripts/build-android-local.ps1 -Connection Emulator`.

Revisión visual Android y aceptación integral CLI-005/006/010 y PAG-004 pendientes. No acredita abonos bancarios ni aceptación del piloto.

Resultado local: análisis sin observaciones, 65 pruebas Flutter y 56 pruebas de integración MVP/arquitectura aprobadas. APK instalado en `emulator-5554`; SHA-256 `84C0945BC804B2F6E76FDD9D62B97CB7DEE7BC48E52712A1A6C5B0A5318ADF55`.
