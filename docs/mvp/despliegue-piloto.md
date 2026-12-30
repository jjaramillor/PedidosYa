# Configuración independiente del piloto

El Compose de la raíz sigue siendo desarrollo. `infra/pilot/compose.yaml` prepara un entorno independiente, proyecto `pedidosya-pilot`, con volúmenes propios, entorno Production y pagos manuales. No incluye Mailpit, sandbox ni datos DEMO. No ejecutar las semillas de desarrollo en este proyecto.

## Datos necesarios

Dominio base confirmado por el usuario: `me365.store`. Consulta DNS de solo lectura: NS `ns35.domaincontrol.com`/`ns36.domaincontrol.com`, A raíz `23.227.38.65`; no se obtuvo respuesta A para `delivery.me365.store`. La IP raíz coincide con la [IP documentada por Shopify](https://help.shopify.com/en/manual/domains/domains-terminology); esto no verifica titularidad, actividad de una tienda ni acceso al proveedor. Propuesta pendiente de confirmar: `delivery.me365.store` como origen único para web/API, conservando el dominio raíz. No se modificaron registros ni se publicaron servicios. Faltan servidor/IP, acceso DNS y SMTP. Reconsultar antes de aplicar cualquier cambio.

- Dominio concreto y acceso DNS, servidor Linux con Docker/Compose, IP y acceso de despliegue.
- SMTP con STARTTLS, host/puerto, usuario y contraseña si requiere autenticación, remitente verificado. Confirmar SPF/DKIM y política DMARC con el proveedor; la aplicación no verifica el dominio por sí misma.
- Versiones y contenido publicados de términos/privacidad, contacto y responsable operativo.
- Cuenta/QR de plataforma y operador para activar Yape/Plin posteriormente. No son necesarios para generar el paquete; las billeteras nuevas permanecen deshabilitadas en la base.

No enviar contraseñas por chat ni guardarlas en Git. No se han configurado datos reales ni contratado servicios mediante esta preparación.

## Preparar archivos privados

Desde PowerShell 7 en la raíz, reemplazar los valores de ejemplo por los verificados. Si el SMTP requiere contraseña, introducirla con Read-Host (no escribirla como argumento literal):

```powershell
$smtpSecret = Read-Host 'Contraseña SMTP' -AsSecureString
./scripts/initialize-pilot.ps1 -Domain 'pedidos.dominio-real.pe' -SmtpHost 'smtp.proveedor-real.pe' -SmtpPort 587 -Sender 'pedidos@dominio-real.pe' -SmtpUser 'USUARIO_REAL' -SmtpPassword $smtpSecret -TermsVersion 'VERSION_PUBLICADA' -PrivacyVersion 'VERSION_PUBLICADA'
./scripts/check-pilot-config.ps1 -ConfigurationPath .artifacts/pilot/pilot/config.private.json -Json
```

Para relay sin autenticación acordado con el proveedor, omitir SmtpUser/SmtpPassword; no asumir que el relay admite envío. El cliente SMTP actual usa TLS mediante STARTTLS; no configurar un puerto de TLS implícito sin comprobar compatibilidad.

El inicializador genera claves aleatorias distintas para JWT, OTP, PostgreSQL y Redis. No imprime valores, inicia servicios ni abre conexiones. El destino `.artifacts/pilot/pilot` está ignorado por Git; si ya existe, rechaza sobrescribirlo para evitar rotación accidental. En Windows protege el directorio con ACL del usuario actual/SYSTEM/Administradores. En Linux usa directorio 0700 y archivos 0644 para poder montarlos en contenedores no root: la protección del directorio padre es necesaria. Configuración contiene secretos en texto plano; proteger sus copias y respaldos.

Archivos: `config.private.json` (configuración efectiva de ASP.NET Core), `postgres.password`, `redis.conf` y `compose.env` (dominio y ruta, sin contraseñas). Environment/PublicOrigin siguen siendo metadatos; el Compose fuerza ASPNETCORE_ENVIRONMENT=Production y monta el JSON como `/app/appsettings.Production.json`.

## Revisar y arrancar en el servidor

Transferir el repositorio y el directorio privado mediante un canal autorizado. Corregir PILOT_PRIVATE_DIR en compose.env con la ruta absoluta del servidor. Mantener el directorio privado con acceso restringido y fuera de cualquier contenido web. Este paso no instala herramientas nuevas en la PC; las herramientas existentes siguen en sus rutas actuales.

```powershell
docker compose --env-file .artifacts/pilot/pilot/compose.env -f infra/pilot/compose.yaml config --quiet
# Ejecutar solo cuando DNS, servidor, secretos y operación del piloto estén listos:
docker compose --env-file .artifacts/pilot/pilot/compose.env -f infra/pilot/compose.yaml up -d --build
docker compose --env-file .artifacts/pilot/pilot/compose.env -f infra/pilot/compose.yaml ps
```

El arranque contactará la autoridad de certificados para el dominio configurado. Conectar DNS A/AAAA al servidor y habilitar 80/443 según la [documentación de HTTPS automático de Caddy](https://caddyserver.com/docs/automatic-https). No iniciar contra dominios de ejemplo ni usar este comando como prueba de DNS. El generador únicamente comprueba sintaxis.

Solo Caddy publica 80/443. API, web interna, PostgreSQL y Redis no publican puertos. Caddy envía `/api/*` y `/hubs/*` directamente a API, conservando Host y sobrescribiendo For/Proto en un salto; el resto va a Angular. Esto evita perder el esquema HTTPS al pasar por el nginx de desarrollo. La API confía solo en IP 172.30.90.10; revisar que la subred 172.30.90.0/24 no colisione antes del despliegue. Si se cambia, actualizar conjuntamente Compose y Forwarding del JSON. CDN o proxy adicional necesitan un diseño específico.

Claves DataProtection, documentos, datos DB/Redis y certificados tienen volúmenes separados. El healthcheck de Redis espera NOAUTH para comprobar que el servidor exige autenticación; la conexión autenticada real se comprueba desde `/health/ready` de la API, que permanece interno. El estado de contenedores no demuestra funcionamiento de los flujos. No publicar el puerto API para diagnosticar.

No ejecutar `down -v` sobre el piloto: elimina volúmenes. No regenerar credenciales ni cambiar el bundle con una base existente; rotar claves y contraseñas requiere un procedimiento separado. No se reutilizan automáticamente los datos locales. El usuario PostgreSQL inicial es el propietario del esquema; revisar privilegios mínimos y separar migración/ejecución antes de abrir al público.

## Criterios pendientes de conexión real

1. HTTPS válido y redirección HTTP, Host permitido, cookies Secure y CSRF desde el navegador público, SignalR/WebSockets y prueba de encabezados falsificados.
2. Registro/ingreso/recuperación OTP entregados en un buzón externo; autenticación TLS y remitente/DNS verificados.
3. Reinicio con persistencia, permisos de documentos y claves, destino externo de backups y restauración de aplicación; fijar imágenes/digests del despliegue validado y procedimiento de reversión.
4. Crear administrador inicial en un proceso único controlado y retirar BootstrapAdminEmail del servicio normal; no publicar una cuenta bootstrap por defecto.
5. Configurar observabilidad/alertas externas: el paquete no incluye un colector productivo. No activar pagos ni invitar usuarios externos hasta cerrar los P0.

Validación reproducible: `./scripts/test-pilot-deployment.ps1` crea únicamente material sintético privado, revisa JSON y contrato Compose sin arrancar servicios. No valida Caddy en ejecución, certificados, SMTP ni volumen real. Referencias: [reverse_proxy y encabezados de Caddy](https://caddyserver.com/docs/caddyfile/directives/reverse_proxy), [secretos de Docker Compose](https://docs.docker.com/compose/how-tos/use-secrets/).
