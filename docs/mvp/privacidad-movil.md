# Privacidad y seguridad en Android

Fecha: 13 de diciembre de 2026. Alcance: MOB-11 a MOB-15, correspondientes a ID-005. Entrada: Mi cuenta → Privacidad y seguridad, tanto para cliente como para repartidor.

La pantalla permite guardar la preferencia opcional de comunicaciones, consultar los últimos 100 consentimientos, cerrar todas las sesiones, retirar términos o privacidad y cerrar la cuenta. Lee las versiones desde `/identity/policies` y utiliza los endpoints autenticados existentes. El retiro obligatorio desactiva la cuenta; el cierre anonimiza el perfil conservando el historial operativo. El servidor mantiene sus permisos y la protección del último administrador.

El retiro exige escribir RETIRAR y el cierre exige CERRAR, además de una confirmación final. No se reenvían estas mutaciones automáticamente. Un rechazo explícito conserva la sesión y muestra el error; ante respuesta incierta se borran las credenciales de este dispositivo y se explica que hay que verificar el resultado. No se declara que el servidor completó una acción sin confirmación.

El cierre centralizado retira las rutas privadas, limpia el estado de cuenta/pedido y detiene el seguimiento. Las escrituras de almacenamiento seguro se serializan y las respuestas de una generación anterior de credenciales se descartan, evitando que un refresh en vuelo reactive la sesión o invalide un ingreso OTP posterior.

## Validación reproducible

- `flutter analyze` en `clients/mobile`.
- `flutter test` en `clients/mobile`: pruebas de preferencia/versiones, historial, confirmaciones, cancelación, retiro, cierre, rechazo 409 y respuesta incierta 503; además, refresh tardío frente al cierre y a un nuevo OTP, y retirada de rutas privadas al cerrar sesión.
- `dotnet test tests/Delivery.Tests/Delivery.Tests.csproj --filter FullyQualifiedName~EpicOneIntegrationTests`: contratos de identidad, consentimiento, anonimización y protección administrativa con usuarios sintéticos.
- Compilación debug para emulador con `scripts/build-android-local.ps1 -Connection Emulator`. APK local: `.artifacts/mobile/Delivery-emulator-privacy-five-debug.apk`.

Estas comprobaciones no ejecutan cierre ni retiro sobre cuentas reales. La revisión visual en Android y la aceptación integral ACE-ID-005 continúan pendientes; instalar el APK no acredita esa aceptación ni constituye una publicación de producción.

Resultado local: análisis sin observaciones, 58 pruebas Flutter y 24 pruebas de identidad aprobadas. APK compilado e instalado correctamente en `emulator-5554`. SHA-256: `8764068E997D78CD0DCAF30B61E5323E80ECE13D7CAAE802C2620896AE531853`. Reporte de integración local: `TestResults/mobile-privacy.trx` (artefacto excluido de Git).
