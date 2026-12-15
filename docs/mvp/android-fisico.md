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

MIUI rechaza pulsaciones remotas con INJECT_EVENTS. La navegación será manual guiada, con comprobación de capturas de Delivery y estado técnico; no se cambia ese permiso ni se interpreta su ausencia como fallo de la app. L0-06 sigue abierto: esta evidencia no acepta compra/reparto, cámara, permisos, batería ni lanzamiento.
