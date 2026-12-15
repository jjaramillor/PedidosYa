# Yape/Plin manual y recuperación de compras

Implementación local del 14 de diciembre de 2026. Alcance: L0-02a y L0-03, cobro en cuenta de la plataforma. No conecta una API bancaria ni transfiere dinero; la verificación y devolución externa corresponden a un operador autorizado. Las pruebas utilizan cuentas y referencias sintéticas.

## Configurar después la cuenta y el QR

Entrada: **Administración → Finanzas → Yape y Plin** (permiso `finance.manage`). Cada billetera permite guardar titular, cuenta/número receptor, URL HTTPS pública de la imagen QR, plazo de 5–60 minutos (15 por defecto) y habilitación, con motivo obligatorio. Se pueden guardar datos incompletos mientras esté deshabilitada. No puede habilitarse sin titular, cuenta y QR HTTPS.

La migración crea Yape y Plin **deshabilitados y vacíos**. No se incorpora un QR ficticio ni se activa una cuenta por defecto. Para agregar el QR después, alojar su imagen en HTTPS e ingresar su URL; la pantalla no sube archivos QR locales. Comprobar titular, recepción desde ambas billeteras y disponibilidad de verificador antes de habilitar cada medio.

Para la salida sin tarjeta: `Payments__Provider=manual`. En el entorno local: `./scripts/run-api.ps1 -Validation -ManualPayments`. Mantiene correo local de validación; no convierte ese entorno en piloto público. `manual` habilita únicamente efectivo sujeto a cobertura/flag y billeteras configuradas. En sandbox siguen disponibles las pruebas de tarjeta para regresión; Mercado Pago conserva su integración anterior.

## Compra y verificación

1. Cliente elige Yape/Plin habilitado y confirma el pedido en web o Android. El servidor revalida la cotización, consume su intención y reserva stock. Un fallo rechaza/cancela sin mostrar un QR válido para transferir.
2. El pago queda `awaiting_verification`; el restaurante todavía no puede aceptar el pedido. Se congela el destino (titular, cuenta, QR y plazo) en ese pago. Cambiar la configuración afecta solamente compras nuevas. El cliente consulta total exacto, titular, cuenta, QR y fecha límite desde Pedidos.
3. El cliente puede reportar referencia de transferencia. Es información **sin verificar** y no cambia el importe recibido ni confirma el pedido. Repetir la misma referencia en el mismo pago no duplica el reporte; una distinta requiere soporte. No debe volver a transferir al recuperar o actualizar.
4. Finanzas consulta la cola de pendientes/devoluciones o busca por ID de pedido. Comprueba el abono en la cuenta real, introduce importe exacto, referencia, motivo y confirma la operación verificada. El servidor exige permiso financiero, total exacto y referencia no utilizada en otro pedido de la misma cuenta normalizada. El abono se registra como recibido y un evento confirma el pedido de forma asíncrona. El pago no se vuelve a capturar en la pasarela al entregar.
5. La entrega y distribución contable usan el cierre existente. Yape/Plin son pagos digitales ya verificados: el repartidor no cobra efectivo ni asume deuda de efectivo por ellos.

El plazo es para **verificar**, no solo para que el cliente reporte. El piloto necesita un operador disponible dentro de ese plazo. Las pantallas retiran instrucciones al vencer/cancelarse, al perder acceso o fallar su consulta; un reporte recibido no debe interpretarse como confirmación bancaria.

## Rechazo, vencimiento y devoluciones

El mantenimiento revisa vencimientos cada 15 segundos. Vencimiento o rechazo cancela el pedido mediante Outbox y compensación existente, liberando reserva de stock/cupón. La revisión comparte bloqueo con vencimiento y cancelación de pago.

Un abono real registrado tarde o después de cancelar se conserva como recibido, pero queda `refund_pending`; no reabre ni envía el pedido al restaurante. Cancelar un pedido con abono confirmado también deja devolución pendiente: **no se inventa una devolución completada**. La devolución genérica anterior rechaza billeteras y remite al flujo manual.

Finanzas debe ejecutar la devolución fuera de la aplicación y luego registrar importe, referencia de transferencia, motivo y operación. Requiere pedido cancelado/devuelto/entregado/cerrado, saldo suficiente y referencia de devolución no reutilizada. El reintento con la misma operación/datos no duplica la devolución ni el ajuste contable. El botón registra una operación externa ya realizada; no envía dinero. Referencias de devolución se consideran únicas globalmente en este registro; referencias de abono, por cuenta normalizada.

## Recuperación y carrito

Web guarda únicamente operación, cotización y método de efectivo/billetera en almacenamiento local separado por usuario. Android usa almacenamiento seguro separado por usuario autenticado. No se guardan tokens de tarjeta ni credenciales de acceso en la intención. Una falla de almacenamiento impide enviar la compra antes de disponer de su intención recuperable.

Si se pierde la respuesta, Pedidos ofrece consultar el mismo ID o reenviar **la misma solicitud**. Un reenvío devuelve el pedido existente incluso después de expirar la cotización; no crea otro. Rechazos definitivos de cotización/medio deshabilitado liberan la intención local para recalcular. El servidor serializa compras por cliente e impide crear otra mientras haya una en `payment_pending`. El resultado puede recuperarse también desde la lista de pedidos si ya se recibió el ID.

El carrito no se borra al recibir un ID ni al quedar pendiente de pago. Se conserva deliberadamente después de confirmar; el usuario puede vaciarlo o calcular otra compra. La cotización se invalida al recuperar/confirmar para evitar repetir accidentalmente la operación. Limpiar almacenamiento local antes de resolver una respuesta incierta pierde el atajo local; la lista del servidor sigue siendo la fuente de pedidos existentes. La restricción de compra pendiente se aplica en servidor aunque se use otro dispositivo.

## Contratos

- Cliente autenticado: `GET /payments/settings`, `GET /payments/wallets`, `GET /orders/{id}/manual-payment`, `PUT /orders/{id}/manual-payment/report` (`message` = referencia).
- Finanzas: `GET/PUT /admin/payments/wallets[/{method}]`, `GET /admin/payments/manual`, `POST /admin/orders/{id}/manual-payment` y `POST /admin/orders/{id}/manual-refunds`.
- Configuración, abonos, reportes, rechazos y devoluciones registran auditoría. Leer instrucciones exige ser comprador o Finanzas; reportar exige ser el comprador. No se proporciona al cliente un endpoint que marque su propio pago como recibido.
- Migración `payments-003`: billeteras/configuración, destino y plazo por pago, recibos/referencias, reportes y referencia de devolución. La prueba de configuración no modifica datos reales del entorno local.

## Verificación y pendientes

La Administración dispone además de una [cola paginada con filtros](cola-billeteras.md) para revisión, incidencias, abonos registrados y devoluciones, sin el límite visual previo de 200 registros.

`ManualWalletTests.cs` cubre ambas billeteras hasta entrega/cierre contable, reporte sin cobro, permisos, importe incorrecto, confirmación concurrente, referencia reutilizada, configuración incompleta, destino congelado, expiración, abono tardío, devolución real idempotente y recuperación del mismo pedido con carrito. `checkout-recovery.ts`/pruebas web comprueban aislamiento por cuenta, exclusión de tokens y ocultación de instrucciones tras vencimiento/cancelación. Flutter prueba reporte pendiente, cancelación y fallo de consulta, almacenamiento por usuario y reapertura tras respuesta perdida sin otro POST ni borrar carrito.

Pendientes para aceptación L0-02/L0-06/L0-08: cuenta/QR reales, operador financiero, abono/devolución reales, revisión visual web/Android, red real y Android físico. Esta implementación y el APK debug no equivalen a lanzamiento público ni aceptación fiscal/financiera.

Resultado local: compilación Angular y 25 pruebas web aprobadas; 80 pruebas de integración MVP/arquitectura aprobadas, más una prueba dirigida adicional del modo manual sin tarjeta. Flutter: 76 pruebas completas aprobadas, análisis sin observaciones y 15 pruebas dirigidas de API/recuperación repetidas tras los últimos ajustes. Reportes: `TestResults/manual-wallet-full.trx`, `TestResults/manual-only-mode.trx`; no se suman reejecuciones como casos distintos.

APK debug compilado e instalado en `emulator-5554`: `.artifacts/mobile/Delivery-emulator-manual-wallet-debug.apk`. SHA-256 `424A5BC71148B62FED921B360342114A8DD26C44520F24B1F0C55BDEDC1240BA`. API local arrancada con `-Validation -ManualPayments`; consulta directa de la base local confirma ambas billeteras deshabilitadas y titular/cuenta/QR vacíos. No se efectuó ni verificó un abono real.
