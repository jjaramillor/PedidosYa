# Preparación local del piloto

Avance del 14 de diciembre de 2026: L0-04a, L0-05a y L0-06a. El usuario aplazó los datos reales de Yape/Plin; no se configuraron ni habilitaron. Tampoco se desplegó un servidor ni se contactó un proveedor externo.

## Acceso OTP Android

El correo queda bloqueado durante una solicitud activa y se muestra el destinatario. Cambiar correo descarta desafío/código y aceptación de registro, conservando la espera del correo anterior. El reenvío es explícito, con contador por correo normalizado; usa el mismo propósito y datos de registro. Un envío nuevo invalida el anterior en servidor. Si se pierde la respuesta del reenvío, se descarta el desafío viejo y se exige esperar: no se sigue verificando un código posiblemente invalidado.

El cliente muestra caducidad y deshabilita confirmación fuera de plazo; admite seis dígitos y autocompletado OTP. Un código incorrecto no destruye la solicitud ni convierte ese error en cierre de sesión, permitiendo corregirlo mientras siga vigente. Respeta `Retry-After` de 429 (60 segundos por defecto si no es válido). No reenvía automáticamente un envío incierto; aplica espera conservadora y mensaje explícito. Los contadores viven en memoria; después de reiniciar, los límites del servidor siguen siendo la autoridad.

No se guarda el OTP ni el correo del contador en disco. Los datos del desafío se limpian al cambiar correo, autenticar o cerrar sesión. No se afirma que el correo haya sido entregado por recibir un ID de desafío. SMTP real y revisión de spam/DNS siguen en L0-05.

## Ubicación de disponibilidad

El mantenimiento elimina coordenadas, zona y fecha de disponibilidad con antigüedad superior a 24 horas y marca al repartidor no disponible. Se ejecuta bajo el mismo bloqueo de asignación que las actualizaciones operativas; no elimina una asignación ni el GPS separado de una entrega activa. Los candidatos ya exigen posición de menos de dos minutos.

Es una retención técnica alineada con la ventana de 24 horas del historial de entrega existente. No constituye aceptación normativa ni sustituye la decisión de privacidad y pruebas físicas L0-06. La prueba adelanta el reloj controlado y verifica eliminación, conservación de datos recientes e independencia del seguimiento activo.

## Comprobación de configuración

Copiar `docs/mvp/pilot-config.example.json` a una ruta privada, por ejemplo `.artifacts/pilot/config.private.json` (excluida de Git), y completar los campos localmente. La plantilla está vacía y falla deliberadamente mientras falten datos.

```powershell
./scripts/check-pilot-config.ps1 -ConfigurationPath .artifacts/pilot/config.private.json -Json
./scripts/test-pilot-config.ps1
```

El primer script es de solo lectura, no abre conexiones ni imprime los valores de configuración. Códigos de salida: 0 si pasan las comprobaciones estructurales, 1 si faltan condiciones y 2 para JSON/archivo inválido. Revisa ambiente, HTTPS/origen, AllowedHosts, conexiones declaradas, longitud/separación de claves, SMTP/TLS/remitente, versiones de políticas, rutas persistentes declaradas, modo manual, trabajador y ausencia de bootstrap. No prueba aleatoriedad de claves, DNS, certificados reales, entrega SMTP, existencia/permisos de volúmenes, banco ni aptitud del lanzamiento. `Environment` y `PublicOrigin` son metadatos de revisión; no configuran por sí mismos el proceso ni el dominio.

No usar datos reales en la plantilla versionada. La prueba automática genera únicamente configuración sintética bajo `.artifacts` y comprueba que las claves no aparezcan en la salida. La contraseña real no se solicita en el chat ni se publica en el informe.

## Proxy HTTPS explícito

Sin proxy, `Forwarding:Enabled=false` mantiene el comportamiento local/directo. Si TLS termina en un proxy, configurar:

```json
"Forwarding": {
  "Enabled": true,
  "TrustedProxies": ["IP_REAL_DEL_PROXY"]
}
```

Solo admite de 1 a 16 IP concretas, sin nombres DNS, CIDR ni comodines. No hay IP real preconfigurada. Procesa `X-Forwarded-For` y `X-Forwarded-Proto` desde esas direcciones, un salto y con recuentos simétricos; no procesa `X-Forwarded-Host`. El proxy debe sobrescribir ambos encabezados y preservar el Host público; la aplicación debe recibir tráfico únicamente por la ruta de red prevista. Definir AllowedHosts con el dominio real y revisar firewall, cookies, CSRF y WebSockets en el piloto.

El proceso rechaza `ASPNETCORE_FORWARDEDHEADERS_ENABLED=true` para impedir que el modo automático sustituya esta lista explícita. No habilitar simultáneamente ese mecanismo. Las configuraciones con más de un proxy requieren diseño y prueba específica: este bloque soporta un salto, no adivina rangos de infraestructura ni confía en cualquier origen.

Referencias oficiales: [proxy y balanceador en ASP.NET Core 10](https://learn.microsoft.com/en-us/aspnet/core/host-and-deploy/proxy-load-balancer?view=aspnetcore-10.0) y [KnownIPNetworks en .NET 10](https://learn.microsoft.com/en-us/dotnet/api/microsoft.aspnetcore.builder.forwardedheadersoptions.knownipnetworks?view=aspnetcore-10.0). Se emplea la API vigente para evitar los miembros obsoletos.

## Evidencia

- Flutter: pruebas de correo/espera, reenvío, caducidad, código incorrecto, envío perdido, 429 y transporte Retry-After.
- Integración MVP/arquitectura: `TestResults/availability-retention.trx`, con prueba de retención independiente de la entrega.
- Identidad y proxy: `TestResults/pilot-proxy-identity.trx`; proxy desconocido no cambia esquema/IP y Host reenviado no se acepta.
- Script: 18 casos estructurales, incluyendo JSON inválido sin exponer contenido; sin DNS ni conexiones externas.

Pendiente: dominio/servidor y SMTP reales, certificado/proxy desplegado, Android físico y firma propia, políticas finales y aceptación de recorridos. Las pruebas locales y estos scripts no habilitan producción.

Resultado local: análisis Flutter sin observaciones y 82 pruebas móviles completas aprobadas; 82 pruebas MVP/arquitectura y 32 pruebas de identidad/proxy aprobadas en sus suites respectivas; 18 comprobaciones estructurales del script aprobadas. No se suman reejecuciones como casos nuevos. API local reiniciada en modo manual y `/health/ready` devuelve `Healthy`.

APK debug instalado en `emulator-5554`: `.artifacts/mobile/Delivery-emulator-pilot-readiness-debug.apk`. SHA-256 `9138EB2D05CC22934C4BE726EA54B4E41B7C57699224EF7E0F20187939821CF2`. No se conectó un Android físico ni se configuraron credenciales reales.
