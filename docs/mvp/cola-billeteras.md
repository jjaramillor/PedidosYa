# Cola operativa de Yape y Plin

Acceso: Administración → Finanzas → Yape y Plin. La cola usa páginas de 50 resultados, muestra total y permite avanzar/retroceder sin el límite previo de 200 registros. Aplicar filtros por estado, billetera y existencia de referencia reportada por el cliente. Los cambios de filtros se aplican al pulsar el botón; navegar conserva la consulta aplicada.

La vista inicial contiene pagos por verificar, devoluciones pendientes, vencidos, cancelados y rechazados. Los abonos registrados y pagos devueltos se consultan eligiendo su estado explícito. Se atienden primero devoluciones pendientes, después verificaciones por vencimiento más próximo y finalmente incidencias por antigüedad. Los empates usan fecha e identificador estable. Una referencia reportada nunca marca dinero recibido.

Cada fila abre el detalle existente, con la cuenta congelada al comprar y los controles de abono/devolución reales. La búsqueda directa por ID sigue disponible. Un fallo de consulta vacía las filas anteriores y muestra error; no presenta resultados viejos como actualizados. La navegación es una consulta en vivo: si otros operadores cambian estados entre páginas, puede cambiar la composición. Actualizar o reaplicar filtros para reconciliar; no es exportación de una instantánea financiera.

Contrato nuevo: `GET /api/v1/admin/payments/manual/queue?state=&method=&reportedOnly=false&page=1&pageSize=50`. Respuesta `{rows,total,page,pageSize}`. Cada fila incluye `orderId`, `method`, `state`, `amount` en céntimos, `expiresAt` y `customerReference` sin verificar. Requiere `finance.manage`; valida estados y billeteras permitidos, páginas de 1 a 100000 y tamaño de 1 a 100. Conteo y filas comparten transacción PostgreSQL Repeatable Read dentro de cada respuesta. Se conserva el endpoint anterior por compatibilidad.

No modifica configuración de cuentas/QR, no conecta con bancos ni habilita medios. L0-02 sigue pendiente de cuenta/QR reales, responsable y aceptación operativa; L1-03 conserva revisión visual/accesibilidad.

## Verificación local

Compilación Angular y 25 regresiones web existentes aprobadas. Suite de integración MVP/arquitectura: 84 casos aprobados (`TestResults/manual-queue.trx`). Los casos nuevos verifican 206 pagos sin repetición entre páginas, orden de vencimiento/prioridad, filtro de referencias sin capturar dinero, límites y permisos. La validación visual de los nuevos controles queda pendiente; la compilación no se presenta como aceptación de UI.

Ampliación dirigida: dos casos aprobados en `TestResults/manual-queue-http.trx`, incluyendo acceso HTTP con rol únicamente financiero, parámetros inválidos y denegación del detalle privado del pedido. Se corrigió la creación del scope de RoleService en la preparación de esa prueba; no cambió código productivo tras la suite completa. Esta reejecución no se suma como casos distintos a los 84.

Requisito de las pruebas en este equipo: Docker Desktop activo y `DOCKER_HOST=npipe://./pipe/dockerDesktopLinuxEngine`. Los intentos iniciales sin motor o con una URI no admitida fallaron antes de ejecutar los casos; la ejecución aprobada corresponde al entorno corregido.
