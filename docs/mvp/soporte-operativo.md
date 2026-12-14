# Soporte operativo

Fecha: 13 de diciembre de 2026. Tareas IMP-SUP-01 a IMP-SUP-05. Entrada: Administración → Soporte, permiso `support.manage`.

## Cola y asignación

La cola filtra los últimos 200 casos cargados por estado, SLA vencido, asignación propia/sin asignar y asunto/ID del pedido. Ordena primero activos por fecha límite. No representa un conteo global fuera del límite existente; requiere actualización explícita para recuperar cambios.

`PUT /support/cases/{id}/assignment` permite al operador tomar el caso para sí o liberarlo. Usa bloqueo por caso compartido con cambios de estado, mensajes y evidencias. Otro operador no puede tomar/liberar un caso asignado a un tercero; casos resueltos/cerrados rechazan cambios de asignación. La misma intención repetida no duplica auditoría. El editor inicializa estado y resolución desde el caso seleccionado; `PreserveAssignment=true` conserva al responsable actual bajo bloqueo al cambiar estado, evitando borrarlo por datos antiguos del formulario.

## Respuestas y evidencias

`PUT /support/cases/{id}/notes/{operation}` registra un mensaje una sola vez, por operación, cuenta, caso y contenido. Repetir una operación con otro contenido devuelve conflicto. Un reintento idéntico confirmado previamente sigue siendo válido después del cierre; un mensaje nuevo no. El POST anterior conserva compatibilidad y utiliza el mismo bloqueo, pero no ofrece una clave de reintento al cliente antiguo.

La respuesta del operador es visible al solicitante; no es una nota privada. El borrador conserva operación para el mismo caso/texto recortado. Tras un fallo se puede consultar o reenviar explícitamente ese borrador sin duplicarlo. Cambiar texto genera otra intención. No hay reenvío automático ni persistencia del borrador después de cerrar/recargar la página.

`PUT /support/cases/{id}/evidence/{document}` vincula un documento propio a un caso accesible abierto/en investigación, con máximo 20 evidencias. Repetir el mismo vínculo no duplica filas ni eventos, incluso tras cierre; agregar otro documento después del cierre falla. Administración separa subida y vínculo, conserva el documento pendiente si falla este último y permite reintentar sin subir otra copia. Si se pierde la respuesta de la subida antes de obtener el ID, no se afirma haberla completado. Los controles de archivo, propiedad y descarga permanecen en el servidor. La imagen se previsualiza dentro de Soporte.

## Historial

`GET /support/cases/{id}/history` aplica el mismo acceso del detalle (solicitante u operador) y devuelve los últimos 200 eventos, más recientes primero: apertura, toma/liberación, mensaje, evidencia y estado. Se registra transaccionalmente junto al cambio. No se inventan eventos de casos anteriores a esta migración. Las notas y resolución se consultan en el detalle; el historial no duplica su texto.

## Verificación

- `npm run build` y `npm run test:tracking` desde `clients/web`.
- Pruebas web de orden/prioridad y filtros combinados, identidad de reintento por caso/mensaje y validación del borrador.
- `SupportOperationsTests.cs`: competencia por asignación, conservación del responsable, mensajes concurrentes/idempotentes, contenido conflictivo, cierre, propiedad y repetición de evidencias e historial privado.
- Suite MVP/arquitectura, reporte local: `TestResults/support-operations.trx`.

Pendientes: revisión visual del operador, descarga PDF por interfaz y aceptación integral ADM-006. No se cambiaron Flutter ni el APK en este bloque.

Resultado local: compilación de producción Angular, 23 pruebas web y 65 pruebas de integración MVP/arquitectura aprobadas. Persisten los avisos CommonJS de los proveedores existentes.
