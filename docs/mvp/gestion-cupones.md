# Gestión de cupones

Fecha: 13 de diciembre de 2026. Tareas IMP-PRO-01 a IMP-PRO-05. Entrada: Administración → Configuración → Cupones, con permiso `promotions.manage`.

## Funciones y contratos

- `GET /admin/coupons?search=&active=` consulta hasta 200 resultados ordenados por fecha de inicio/ID. Búsqueda de código y filtro de habilitación; el estado visible diferencia pausado, programado, vencido, agotado y vigente. La consulta requiere permiso de promociones.
- `PUT /admin/coupons/{id}` crea/edita fechas, importes, financiación y límites. El código normalizado y la sucursal son inmutables en un cupón existente; cambios incompatibles devuelven 409. Un código ocupado devuelve un conflicto legible. El editor convierte moneda/porcentaje y fechas locales sin desplazar el instante.
- `PATCH /admin/coupons/{id}/activation` pausa/reactiva únicamente la habilitación con motivo obligatorio y auditoría solo ante cambio. Comparte el bloqueo del cupón con la confirmación de reservas; pausar impide nuevas confirmaciones con él, sin alterar pedidos confirmados. Reactivar no reinicia fechas ni cupos.
- `GET /admin/coupons/branches` devuelve referencias de sucursales para el selector de alcance, autorizado por promociones sin exigir `configuration.manage`. Se puede crear con alcance global o una sucursal específica.
- La lectura incluye ocupados, liberados y restantes globales (mínimo cero). Ocupados cuenta usos no liberados, incluyendo reservas/pedidos confirmados. Liberados cuenta registros liberados, no unidades vendidas ni devoluciones monetarias. El límite por cliente sigue validándose al confirmar; no se exponen identidades de clientes. Índice por cupón/cliente/estado.

El editor conserva ID durante la vida del borrador y no reenvía automáticamente mutaciones. Tras guardar o activar consulta el servidor. Si se pierde una respuesta se muestra el error y se puede consultar/reintentar explícitamente. No se promete conservación tras recargar/cerrar el navegador. Un borrador nuevo puede volverse a enviar al mismo ID; no crea otra campaña. Los pedidos confirmados conservan sus snapshots; una cotización pendiente revalida las condiciones antes de convertirse en pedido.

Reducir límites no elimina usos históricos. Un cupón habilitado puede estar fuera de fecha, agotado o no cumplir condiciones de una compra; la interfaz lo distingue y el servidor sigue siendo la autoridad al confirmar.

## Verificación

- `npm run build` y `npm run test:tracking` desde `clients/web`.
- Pruebas web: conversión exacta de centavos/puntos básicos, fechas con milisegundos, alcance global/específico, validaciones y límites de estados temporales.
- `CouponManagementTests.cs`: permisos HTTP, edición conservando usos e importes confirmados, identidad inmutable, código duplicado, liberación de cupos, pausa idempotente auditada y rechazo de cotización mientras está pausado.
- Suite MVP/arquitectura y reporte local: `TestResults/coupon-management.trx`.

Revisión visual y aceptación integral PRO-001 pendientes. No se cambiaron Flutter ni el APK en este bloque; los acuerdos de financiación y aceptación de promociones del piloto siguen abiertos.

Resultado local: compilación de producción Angular, 21 pruebas web y 62 pruebas de integración MVP/arquitectura aprobadas. Persisten los avisos CommonJS de los proveedores existentes.
