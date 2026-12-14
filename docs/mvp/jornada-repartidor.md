# Jornada e historial del repartidor

Fecha: 13 de diciembre de 2026. Tareas MOB-21 a MOB-25.

## Operación

`POST /couriers/pause` actúa únicamente sobre el repartidor autenticado, bajo el mismo bloqueo de asignación. No requiere ubicación, zona ni GPS y registra auditoría solo si cambia la disponibilidad. Impide nuevas asignaciones; no cancela ofertas recibidas o entregas aceptadas. El móvil utiliza este endpoint también desde el botón principal para desactivar una jornada, incluso si el GPS falló al recuperar la sesión.

El perfil propio añade zona, coordenadas y fecha de última posición. La app recupera disponibilidad al restaurar sesión y verificar OTP. Zona y disponibilidad permite consultar y actualizar esos datos: primero obtiene GPS, valida cobertura y después guarda disponibilidad activa. Las escrituras no se reenvían automáticamente; una respuesta incierta en esa pantalla exige actualizar el estado, sin afirmar éxito. Se advierte si la ubicación registrada no es reciente. Este control no proporciona ubicación continua mientras la app está cerrada ni sustituye el seguimiento de entregas.

`GET /couriers/history` devuelve solo entregas finalizadas del usuario autenticado, con páginas de 1–100 elementos (20 por defecto), ordenadas por fecha e ID descendentes. El cursor incluye ambos valores para no perder registros con igual fecha. La respuesta excluye PIN, direcciones y GPS. La lista de entregas activas excluye ahora las entregadas. La pantalla conserva páginas tras fallos y permite abrir el registro de solo lectura: comercio, productos/opciones, total original, método e historial de estados. El total del pedido no se presenta como ganancia. No habilita transiciones ni muestra PIN.

Movimientos de ganancias reutiliza el extracto propio autorizado y permite filtrar los últimos 200 movimientos cargados por tipo y ventana móvil de 7/30 días. Muestra cantidad y neto firmado del filtro; no modifica el saldo, liquida ni acredita transferencias. Movimientos fuera de esas 200 filas no se incluyen en el resultado.

## Validación reproducible

- `flutter analyze` y `flutter test` desde `clients/mobile`.
- `courier_operations_test.dart`: pausa con GPS denegado, cobertura antes de activación, posición antigua, paginación con fallo/reintento, detalle de solo lectura y filtros por fecha/tipo con importes negativos.
- `widget_test.dart`: pausa principal tras fallo de GPS al restaurar jornada activa; regresión de vencimiento de ofertas con navegación actualizada.
- `CourierOperationsTests.cs`: pausa HTTP idempotente sin ubicación conservando asignación/posición; historial privado, límites, cursor con fechas iguales y exclusión de entregadas de las activas.
- Suite MVP/arquitectura: `dotnet test tests/Delivery.Tests/Delivery.Tests.csproj --filter "FullyQualifiedName~MvpIntegrationTests|FullyQualifiedName~Architecture"`. Reporte local: `TestResults/courier-operations.trx`.
- APK: `.artifacts/mobile/Delivery-emulator-courier-operations-debug.apk`.

Pendientes: revisión visual Android, permisos/GPS en dispositivo físico y aceptación integral REP-002/010. La pausa no sustituye el procedimiento operativo de atender una entrega ya aceptada.

Resultado local: análisis sin observaciones, 71 pruebas Flutter y 58 pruebas de integración MVP/arquitectura aprobadas. APK compilado e instalado en `emulator-5554`; SHA-256 `D38EA8ABC93F3D320998AFA887C3BA2599BC207661888DEDC0C2D5597D66DA42`.
