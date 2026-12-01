# Asignación: vehículo, capacidad y preparación

Implementación y validación local del 1 de diciembre de 2026 para F3-03 y RN-008. No equivale a aceptación integral de REP-004 ni a autorización del piloto.

## Criterio operativo implementado

Cada sucursal puede configurar vehículos admitidos, máximo opcional de unidades de producto por vehículo, velocidad para estimar llegada, radio máximo de recogida y plazo de oferta al repartidor. Administración/Configuración ofrece controles con permiso `configuration.manage`, motivo obligatorio y auditoría.

La capacidad es **una entrega activa por repartidor** y, si se configura, un máximo de unidades calculado sumando cantidades de las líneas del pedido. Los adicionales no cuentan como paquetes separados. El modelo no tiene peso ni volumen: estos límites no certifican capacidad física ni aptitud real para transportar alimentos. Operación debe ajustar las políticas para el piloto.

Sin política guardada se admiten bicicleta, moto y auto, sin límite por unidades, radio de recogida de 20 km, estimación de 20 km/h y oferta de 60 segundos. Se conservan el radio y el plazo anterior y se usa la misma aproximación de velocidad que el ETA local existente; no se atribuyen velocidades reales a vehículos.

## Selección y revalidación

1. Se filtra aprobación y cuenta activa, disponibilidad, misma zona, posición de menos de dos minutos y capacidad libre. Una oferta pendiente vigente también reserva al repartidor para ese pedido.
2. Se aplican los vehículos/unidades/radio de la sucursal. La ubicación de recogida y preparación proceden de la cotización del pedido; cambios posteriores en el catálogo no mueven la recogida del pedido existente.
3. Se calcula llegada aproximada: distancia en línea recta / velocidad configurada. Preparación restante: minutos de la cotización desde la primera aceptación real del restaurante. Preparando no reinicia ese plazo; Listo lo lleva a cero. Sin aceptación registrada se usa conservadoramente el plazo completo, no la antigüedad del checkout.
4. Se elige el retiro estimado más temprano, `máximo(llegada, preparación restante)`. En empate, menor espera en restaurante, menor distancia y finalmente identificador estable. Un único instante de reloj se comparte entre candidatos.
5. Rechazados o vencidos no se vuelven a ofrecer automáticamente para el mismo pedido. Vencer libera capacidad para otros pedidos; una oferta nueva usa el plazo propio del repartidor, separado de la aceptación del comercio.

Con veinte minutos de preparación, llegadas en tres y trece minutos permiten retirar al mismo tiempo; se prefiere trece para reducir espera. Si el pedido está listo, gana la llegada más temprana. Esto no optimiza una flota completa ni usa tráfico/rutas reales.

Aceptar una oferta vuelve a comprobar los filtros, incluyendo cambios de política, disponibilidad y posición. Una oferta puede rechazarse aunque sus requisitos hayan cambiado. El bloqueo de asignación serializa creación, aceptación, cambios de disponibilidad/revisión y política para evitar nuevas ofertas simultáneas al mismo repartidor.

Reasignación manual aplica los mismos filtros obligatorios dentro de ese bloqueo y exige permiso/motivo; el operador puede escoger cualquier candidato elegible. Conserva el bloqueo posterior al retiro. Repetir una reasignación al repartidor ya asignado no genera otra asignación/evento/auditoría, aunque su disponibilidad cambie después. Cambiar política no retira automáticamente entregas ya asignadas.

## Contratos y persistencia

- `GET /admin/dispatch/branches`: referencias de sucursales, hasta 500, con permiso de configuración.
- `GET/PUT /admin/branches/{id}/dispatch-policy`: política efectiva/guardado validado y auditado. Rechaza sucursal inexistente, vehículos repetidos/desconocidos, reglas vacías, límites inválidos y motivo vacío.
- `dispatch-002`: nueva tabla del propio módulo, sin leer tablas de Merchants directamente. Directorio de comercios expone referencias por contrato.
- Orders expone `AcceptedAt` derivado de sus transiciones; `orders-002` añade índice para esa consulta. No se reescriben cotizaciones ni transiciones históricas.

## Evidencia de pruebas y web

**62 pruebas .NET aprobadas**, cero omitidas, en `TestResults/dispatch-policy-final.trx`: 44 de integración MVP (nueve nuevas de asignación), once de política, cuatro de afiliación y tres de arquitectura. Las pruebas nuevas cubren ranking/preparación, suma de unidades, radio, desempate, validación y permisos HTTP, política por sucursal, revalidación al aceptar, exclusión de reservas pendientes, oferta/aceptación concurrentes, reasignación idempotente, rechazo y vencimiento. Se mantienen las regresiones de reasignación posterior al retiro, aislamiento GPS y flujo de pagos.

El primer intento se corrigió por reglas del analizador de pruebas y por la inicialización de RoleService fuera de su ámbito de servicios. Se repitió el conjunto después de corregirlo y tras reforzar el reintento manual con disponibilidad modificada. No se relajaron los controles de producción.

**13 pruebas web aprobadas**, compilación Angular de producción aprobada con avisos CommonJS existentes de Mercado Pago y Leaflet. Logs locales: `D:/Development/PedidosYa/temp/dispatch-policy-final.log` y `dispatch-policy-web-build.log`. No hay cambios Flutter; no se recompiló el APK en este avance.

En Chrome se abrió Administración/Configuración y se consultaron sucursales. Cambiar de sucursal ocultó el formulario anterior hasta cargar su política. En Sucursal QA 41d27e69 se guardó solo moto, máximo dos unidades, velocidad 25 km/h y oferta de 90 segundos; cargar de nuevo conservó los valores. Después se restauraron por la misma interfaz los tres vehículos, límites vacíos, velocidad 20 km/h, radio 20 km y oferta 60 segundos. La base local confirmó esos valores y dos auditorías de guardado. No se modificaron pedidos para este ensayo visual; la selección real y las restricciones se comprobaron en integración aislada.

[Controles de asignación](asignacion-politica-administracion.jpg). Las políticas del entorno de pruebas no son parámetros aprobados para operar con personas reales. Siguen pendientes las excepciones Android, GPS en segundo plano, PDF y validación del piloto.
