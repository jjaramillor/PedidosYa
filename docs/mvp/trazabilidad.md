# Trazabilidad de las 44 funcionalidades MVP

La tabla relaciona la implementación inicial con la sección 7. **La aceptación integral por funcionalidad sigue pendiente**. Docker ya está operativo; existen pruebas de integración y un recorrido HTTP aprobado, además de aceptación parcial de cliente y comercio web. Consultar [estado documentado](README.md) y [revisión de alcance](revision-alcance.md). Una ruta o pantalla implementada no equivale a aceptación funcional.

Los contratos de API listados usan el prefijo `/api/v1`, salvo el hub de SignalR y los eventos. La matriz original permanece en `matriz-original.json`.

| ID | Funcionalidad original | Módulo | Contrato principal | Cliente / detalle |
|---|---|---|---|---|
| ID-001 | Registro y OTP | Identity | `identity/otp/request; identity/otp/verify; identity/browser/verify` | Web y móvil |
| ID-002 | Inicio y recuperación de sesión | Identity | `identity/login; identity/recovery; identity/sessions/refresh; identity/browser/refresh` | Web y móvil |
| ID-003 | Roles y permisos | Identity | `identity/admin/roles; identity/admin/users/{id}/roles; identity/access` | Web administración |
| ID-005 | Gestión de consentimiento y cuenta | Identity | `identity/consents; identity/account; identity/browser/close-account` | Web cuenta; móvil privacidad y seguridad ([evidencia](privacidad-movil.md)) |
| CLI-001 | Direcciones y geolocalización | Customers | `addresses; maps/settings` | Web con mapa; móvil con ubicación |
| CLI-002 | Validación de cobertura | Configuration | `coverage; quotes` | Web y móvil |
| CLI-003 | Búsqueda y filtros | Merchants | `catalog/search` | Web y móvil; filtros extendidos en web |
| CLI-005 | Catálogo y detalle de producto | Merchants | `catalog/branches/{id}` | Web y móvil; detalle Flutter con foto HTTPS, descripción, alérgenos y configurador por grupos (13/12/2026) |
| CLI-006 | Carrito y totales | Pricing | `cart; quotes` | Web y móvil; Flutter recupera carrito, agrupa opciones iguales, modifica cantidades y exige recuperar estado ante guardado incierto |
| CLI-007 | Checkout y confirmación | Orders, Payments | `orders; orders/{id}/payment; orders/{id}/manual-payment` | Web/móvil con recuperación de intención y carrito; Yape/Plin manual configurable ([evidencia](billeteras-manuales.md)); tarjeta tokenizada web diferida de salida inicial |
| CLI-008 | Seguimiento en tiempo real | Orders, Deliveries | `orders/{id}; deliveries/{id}; /hubs/orders` | Web SignalR y mapa; móvil actualiza cada 10 s |
| CLI-010 | Calificaciones | Customers | `orders/{id}/rating` (GET/POST) | Web y móvil; estrellas, consulta privada persistida y recuperación tras envío incierto ([poscompra](poscompra-movil.md)) |
| COM-001 | Afiliación y validación | Merchants | `documents; merchants; merchants/{id}/decision` | Web comercio y administración |
| COM-002 | Cadenas y sucursales | Merchants | `merchants/{id}/branches; merchant/branches; merchant/branches/{id}/members` | Web comercio; equipo por correo y roles de sucursal |
| COM-003 | Horarios y pausas | Merchants | `merchants/{merchant}/branches/{branch}; merchant/branches/{id}/pause` | Web horarios diarios; pausa parcial por duración y motivo ([evidencia](carta-pausas-comercio.md)) |
| COM-004 | Menús, categorías y productos | Merchants | `merchant/branches/{id}/products` | Web comercio; filtros, copias pausadas y vista previa de borrador |
| COM-005 | Variantes y adicionales | Merchants, Pricing | `merchant/branches/{id}/products; cart; quotes` | Web creación/edición de opciones y límites por grupo; selección móvil |
| COM-006 | Precio, stock y disponibilidad | Merchants | `merchant/branches/{branch}/products/{id}` | Web comercio |
| COM-007 | Gestión operativa del pedido | Orders, Deliveries | `orders?branchId={id}; orders/{id}/actions; deliveries/{id}` | Web comercio |
| COM-010 | Reportes y liquidaciones | Ledger | `statements/merchant/{id}; settlements/{id}; admin/settlements/merchant/{id}` | Web comercio y finanzas; detalle paginado de movimientos del cierre y referencia de pago registrada |
| REP-001 | Alta y documentos | Dispatch | `documents; couriers/apply; admin/couriers/{id}/decision` | Móvil y web administración |
| REP-002 | Disponibilidad y zona | Dispatch, Configuration | `couriers/availability; couriers/pause; couriers/profile; coverage` | Móvil; pausa sin GPS, consulta de jornada y actualización de zona/posición ([evidencia](jornada-repartidor.md)) |
| REP-003 | Oferta y aceptación | Dispatch | `couriers/offers; couriers/offers/{id}/decision` | Móvil |
| REP-004 | Asignación automática básica | Dispatch | `Eventos orders.state-changed; trabajador MvpMaintenance` | Vehículo/unidades por sucursal, reserva de oferta y ranking por retiro estimado, espera y distancia |
| REP-005 | Navegación y llegada | Deliveries | `deliveries/{id}/actions: arrived` | Móvil y navegación externa |
| REP-006 | PIN de retiro | Deliveries | `deliveries/{id}/actions: picked_up` | Móvil; comercio obtiene PIN por API/web |
| REP-007 | GPS y seguimiento | Deliveries | `deliveries/{id}/location` | Móvil, solo entrega activa; web seguimiento |
| REP-008 | Prueba de entrega | Deliveries | `documents; deliveries/{id}/actions: delivered` | Móvil PIN o fotografía y confirmación de efectivo |
| REP-010 | Ganancias e incentivos | Ledger | `statements/courier/{id}; settlements/{id}; admin/orders/{id}/incentives` | Móvil ganancias, filtros de movimientos y detalle de liquidación; web incentivo manual |
| PAG-001 | Pago con tarjeta | Payments | `orders; orders/{id}/payment; payments/webhooks/mercadopago` | Web CardForm; adapter Mercado Pago; sandbox Development |
| PAG-002 | Pago en efectivo configurable | Configuration, Payments, Ledger | `admin/parameters/cash.enabled; admin/zones; admin/couriers/{id}/cash-collections` | Web/móvil; confirmación del repartidor y rendición manual |
| PAG-003 | Tokenización segura | Payments | `payments/settings; orders` | Campos alojados por proveedor; sin PAN/CVV en backend |
| PAG-004 | Reembolso parcial o total | Payments, Ledger | `admin/orders/{id}/refunds; admin/orders/{id}/manual-refunds` | Web finanzas/soporte; billeteras requieren Finanzas y registro de devolución externa realizada con referencia, no transferencia automática |
| PAG-005 | Conciliación de pasarela | Payments | `admin/payments/reconcile` | Web finanzas; sandbox identificado como simulado |
| PAG-006 | Comisiones y liquidaciones | Pricing, Ledger | `statements/{kind}/{id}; settlements/{id}; admin/settlements/{kind}/{id}; admin/settlements/{id}/paid` | Web/móvil: detalle del cierre, suma de movimientos y registro de pago manual; sin verificación bancaria |
| PRO-001 | Cupones básicos | Pricing | `admin/coupons; admin/coupons/{id}/activation; admin/coupons/branches; quotes` | Web gestión, alcance y cupos; aplicación web/móvil ([evidencia](gestion-cupones.md)) |
| ADM-001 | Gestión de participantes | Identity, Merchants, Dispatch | `identity/admin/users; merchants/{id}/decision; admin/couriers/{id}/decision` | Web administración |
| ADM-002 | Zonas y polígonos de cobertura | Configuration | `admin/zones` | Web vértices del polígono; validación PostGIS |
| ADM-003 | Tarifas y comisiones | Configuration, Pricing | `admin/zones; quotes` | Web administración |
| ADM-004 | Monitoreo global de pedidos | Orders | `orders; orders/{id}; orders/{id}/timeline` | Web administración |
| ADM-005 | Intervención y reasignación | Orders, Dispatch, Deliveries | `orders/{id}/actions; admin/orders/{id}/courier` | Web administración; retiro bloquea cancelación/reasignación |
| ADM-006 | Casos, SLA y evidencias | Support | `support/cases; support/cases/{id}; notes; assignment; evidence; history` | Web/móvil apertura; administración con cola SLA, asignación propia, respuesta idempotente e historial ([evidencia](soporte-operativo.md)) |
| ADM-007 | Parámetros y feature flags | Configuration | `admin/parameters` | Web flags; parámetros adicionales por API |
| ADM-008 | Auditoría | Configuration, Identity | `admin/audit; identity/admin/audit` | Web y API; razones, actor, correlación |
