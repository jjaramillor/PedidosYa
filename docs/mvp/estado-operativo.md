# Estado operativo para el piloto

Administración → Auditoría incorpora una consulta manual de las colas, disponible solo con `platform.audit.read`. El panel se consulta al abrir esa sección y con Actualizar estado. Muestra hora de lectura y borra los datos anteriores si falla; no muestra una consulta antigua como estado vigente.

`GET /api/v1/admin/operations/status` devuelve únicamente agregados, con `Cache-Control: no-store`: mensajes pendientes, elegibles para ejecución, con reintentos y con diez intentos agotados, antigüedad máxima, pagos manuales por verificar, vencidos aún sin procesar y devoluciones pendientes. No expone payload, correos, OTP, referencias, cuentas ni errores internos. El permiso de auditoría no concede acceso a la cola financiera ni registra abonos.

Señales de atención:

- `worker_disabled`: `Messaging:RunWorker=false`; el trabajador no está habilitado.
- `outbox_exhausted`: existen mensajes con diez intentos o más sin procesar.
- `outbox_backlog`: la antigüedad máxima alcanza `Operations:BacklogWarningSeconds` (120 segundos por defecto, limitado a 30–86400). Es un aviso técnico inicial, no un SLA acordado.
- `manual_expiry_overdue`: pagos manuales vencidos aún en espera de verificación; revisar mantenimiento y Outbox.
- `manual_refund_pending`: abonos por devolver; atender desde Finanzas y registrar la transferencia real.

Pendientes incluye mensajes agotados; listos para ejecutar excluye esos mensajes y los programados para más tarde. Con reintentos incluye intentos 1–9, aunque aún no corresponda ejecutar. Los pagos vencidos forman parte de los pagos por verificar. Son recuentos distintos que no deben sumarse como si fueran categorías disjuntas.

Habilitado refleja configuración, no un heartbeat del trabajador. Las consultas de Outbox y pagos son independientes; no se promete una instantánea transaccional global. Esta pantalla no sustituye `/health/ready`, el envío real SMTP ni alertas externas. No reinicia mensajes: reenviar OTP antiguo o repetir operaciones externas sin diagnóstico puede ser incorrecto. Revisar métricas/logs con correlación y resolver la causa antes de cualquier recuperación.

## Antes del lanzamiento

Configurar responsable, observabilidad externa y alertas con umbrales acordados, comprobar fallo/recuperación en servidor real y repetir respaldo/restauración. La inspección del panel no cierra L1-02. Revisar visualmente los nuevos controles durante el piloto.

## Evidencia local

Compilación Angular y 25 regresiones web aprobadas. La suite MVP/arquitectura obtuvo 84 aprobados de 85: el caso nuevo esperaba una cola inicialmente vacía, pero la preparación ya dejaba un mensaje pendiente. Se corrigió el caso para comparar los recuentos con la base previa y se añadió un caso de cola vacía/umbral mínimo; ambos pasaron en `TestResults/operational-status-corrected.trx`. No cambió código productivo después de aquella suite ni se presenta la ejecución de 85 como totalmente aprobada. Las pruebas verifican permisos HTTP, no-store, ausencia de payload/correlación privada, agotados, reintentos, plazos y devoluciones. Un intento anterior no pudo ejecutar integración por un fallo del motor Docker, recuperado antes de la suite.

Preparación de Android físico: APK debug multi-arquitectura compilado con `build-android-local.ps1 -Connection Usb`, conservado en `.artifacts/mobile/Delivery-usb-pilot-debug.apk`; SHA-256 `B490600F658884DC68BB710557FFD69C8A1E7E87B460CFC37E0A8D39F52B6D52`. Destinos locales por USB (`127.0.0.1` con `adb reverse`); no usar este APK como distribución pública. Al registrar esta evidencia ADB todavía no detectaba teléfono, por lo que no se instaló ni se aceptaron pruebas físicas. API local en modo manual con Mailpit y web reiniciadas; sin configurar cuentas/QR reales.
