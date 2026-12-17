# Validación en Android físico

Dispositivo USB: M2101K6G, Android 13, MIUI 14. App debug 1.0.0 (versionCode 1), paquete `com.example.delivery_mobile`; APK y hash en [estado operativo](estado-operativo.md). No es distribución definitiva.

## Comprobado

- Instalación confirmada por Package Manager tras instalación manual desde Descargas. MIUI bloqueó instalación ADB; no se cambiaron automáticamente ajustes de seguridad.
- Puertos API 8080 y web 4200 enlazados mediante adb reverse; API local Healthy. Requiere USB y servicios locales disponibles.
- El usuario informó ingreso por OTP; se observó pantalla autenticada de repartidor sin ofertas ni entregas. El correo sigue siendo Mailpit local.
- Se detuvo únicamente Delivery (`am force-stop`) y se abrió MainActivity: inicio COLD correcto, sesión conservada y pantalla de repartidor restaurada sin otro OTP. Captura privada `.artifacts/validation/phone-session-restart.png`; no se publica captura del teléfono en Git.

## Próximo recorrido

1. Ganancias, Perfil y regreso a Entregas: errores y accesibilidad.
2. Estado de afiliación y disponibilidad; permisos GPS con alternativa y rechazo explícito. No publicar coordenadas personales en evidencias.
3. Pedido ficticio: oferta, aceptación, retiro, cámara/PIN y entrega; comprobar estado entre roles, importes y parada GPS.
4. Red interrumpida, pantalla bloqueada y GPS en segundo plano. Registrar resultados físicos; el emulador no los sustituye.

Inicialmente MIUI rechazaba pulsaciones con INJECT_EVENTS. El usuario activó Depuración USB (Ajustes de seguridad) y se comprobó control remoto dentro de Delivery. L0-06 sigue abierto: los avances siguientes no aceptan reparto completo, cámara, batería ni lanzamiento.

## Segundo bloque físico

- Recuperación de sesión guardada después de perder el túnel USB: restablecer adb reverse y pulsar Reintentar sesión guardada recupera la pantalla autenticada sin OTP nuevo. La pérdida del túnel local no equivale a ensayo de red móvil en producción. Se observó mensaje técnico de transporte demasiado detallado; pendiente mejorar su presentación.
- Navegación Entregas → Ganancias → Perfil → espacio de cliente, con consulta de saldo S/ 0.00 y perfil sin solicitud de afiliación.
- Lectura real GPS y consulta de cobertura desde Nueva dirección. El permiso ya estaba concedido; no se probó diálogo inicial ni rechazo. No se guardó ubicación real como dirección ni se publican coordenadas personales/capturas en Git.
- Dirección ficticia `QA-Telefono`, consulta de catálogo, detalle del producto ficticio Menú de validación y adición al carrito. Cotización: productos S/ 25.00, envío S/ 6.56, servicio S/ 1.00, total S/ 32.56.
- Confirmación en efectivo contra sucursal QA, observando Pago pendiente y luego Confirmado tras actualizar. Sin dinero real ni preparación/reparto reales.
- Incidencia encontrada al pasar del motivo de cancelación a la confirmación: pantalla de error Flutter `_dependents.isEmpty`. Se detuvo ese recorrido para corregir el ciclo de vida del formulario; la cancelación no se da por aceptada sin repetirla en el teléfono actualizado.

Las evidencias de este bloque están bajo `.artifacts/validation/phone-*.png` y permanecen locales. Pendientes: cancelar/confirmar físicamente tras corrección, afiliación del repartidor, oferta/retiro/entrega, cámara/PIN, GPS bloqueado y permisos rechazados.

Corrección del formulario: los TextEditingController pertenecen al State del diálogo hasta su eliminación, incluyendo la animación de salida. Antes se liberaban al resolverse showDialog, cuando aún podían existir TextField enfocados. Se aplica al motivo de cancelación y al formulario de soporte del cliente. Análisis Flutter sin observaciones y 83 pruebas aprobadas, incluida regresión con campo enfocado y confirmación consecutiva (`form_dialog_test.dart`). La evidencia automatizada no sustituye la repetición física pendiente.

APK corregido `.artifacts/mobile/Delivery-usb-dialog-fix-debug.apk`, SHA-256 `DAACC2F11B14C851BC868ADE58B2DAB89EED837B83311B094B11023257FE4240`: compilado e instalado por ADB con Success antes de la pausa del usuario. Se comprobó apertura de Delivery y sesión conservada después de actualizar. La repetición de cancelación quedó pendiente al interrumpirse las pruebas; no se declara resuelta físicamente.
