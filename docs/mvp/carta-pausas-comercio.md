# Carta y pausas del comercio

Fecha: 13 de diciembre de 2026. Tareas IMP-COM-07 a IMP-COM-11.

## Carta

La búsqueda combina nombre/descripción sin distinguir tildes con categoría y estado de venta: todos, disponible con stock, pausado o sin stock. El contador se refiere a los productos cargados (el endpoint actual limita el catálogo a 500); no se presenta como búsqueda ilimitada. Cambiar de sucursal limpia los filtros y el borrador.

Duplicar crea un borrador independiente: conserva contenido/precios en las unidades correctas, genera nuevos IDs para adicionales, pausa la venta y deja stock cero. No escribe hasta guardar. Tanto productos nuevos como copias se guardan por PUT con ID estable durante la vida del borrador; un reintento manual sobre ese borrador no crea otro producto. No promete conservación del borrador tras recargar/cerrar la página ni protección frente a cambios completos de catálogo desde otro dispositivo.

La edición de opciones conserva su ID, permite cambiar nombre/precio/grupo y normaliza mínimo/máximo en todo el grupo de destino. Se puede cancelar o quitar una opción; el backend vuelve a comprobar que cada grupo tenga suficientes opciones. Debe terminarse/cancelarse una edición antes de guardar el producto. La vista previa muestra el borrador, imagen HTTPS con alternativa si falla, descripción, alérgenos declarados y disponibilidad. La selección de opciones y cantidad calcula un total orientativo y señala grupos incompletos; no añade al carrito ni publica cambios.

## Pausa

`PUT /merchant/branches/{id}/pause` modifica únicamente `paused_until`, con motivo de hasta 500 caracteres, control de propietario/administrador y auditoría solo si cambia el valor. Un plazo futuro no puede exceder 24 horas; null retira la pausa. Conserva horarios, ubicación, preparación y mínimo, evitando el anterior envío de una copia completa de la sucursal para pausar.

Pedidos permite indicar duración de 1–1440 minutos y motivo, consultar la vigencia y reanudar. La intención conserva el plazo absoluto al reintentar la misma acción en la página; no se reenvía automáticamente. Se informa éxito después de confirmar escritura y recuperar estado. Si la recuperación falla se muestra error; actualizar consulta el estado. No cancela pedidos aceptados. Reanudar no fuerza la apertura fuera de horario ni activa una sucursal inactiva.

## Verificación

- Compilación: `npm run build` desde `clients/web`.
- Regresiones web: `npm run test:tracking`, incluyendo filtros combinados, independencia de copias, conservación de IDs y límites de opciones, selección obligatoria, cálculo de adicionales y cantidades inválidas.
- Integración: `MerchantCatalogTests.cs`, dentro de la suite MVP. Pausa por HTTP repetida, permisos, límites temporales, reanudación, auditoría única y conservación de la configuración; persistencia de copia con ID estable y edición posterior de adicionales.
- Reporte local: `TestResults/merchant-catalog.trx`.

Revisión visual escritorio/tablet y aceptación integral COM-003/004/005/006 pendientes. No se cambiaron Flutter ni el APK en este bloque.

Resultado local: compilación de producción Angular aprobada (paquete inicial 426,93 kB; persisten avisos CommonJS de proveedores existentes), 19 pruebas web y 59 pruebas de integración MVP/arquitectura aprobadas. Una prueba adicional dirigida de persistencia/reintento de copia aprobada después de añadir ese caso; informe `TestResults/merchant-copy.trx`.
