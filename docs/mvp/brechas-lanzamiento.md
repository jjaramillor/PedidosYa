# Brechas y prioridades de lanzamiento

Revisión: 14 de diciembre de 2026. Fuentes revisadas: TODO, trazabilidad de las 44 funcionalidades, RN, evidencia de aceptación y código de Pricing/Orders/Payments, web y Flutter. Es una revisión de código/documentación, no una repetición de la aceptación visual ni certificación de producción.

## Alcance de salida solicitado

Perú, restaurantes, PEN y entrega inmediata. El usuario prioriza Yape, Plin y efectivo para salir con una operación sencilla, y confirma que **la plataforma recibirá los pagos Yape/Plin**. Propuesta técnica para el piloto: QR y validación manual contra el abono en esa cuenta, con estados/referencia/auditoría; no depender de una integración automática de billeteras para comenzar. Faltan cuenta/QR concretos y operador responsable. La contabilidad debe reflejar cobro centralizado y posteriores liquidaciones a comercio/reparto. No se habilita un QR genérico ni se registra dinero recibido por una captura del cliente.

Tarjeta se difiere de esta primera salida. La matriz original incluye PAG-001/003/005; conservan su aceptación pendiente y no desaparecen del MVP original. Push/SMS, iOS y funciones adicionales no se dan por comprometidos en el piloto; el alcance final debe indicar canales y límites explícitos. La experiencia compartida Flutter para cliente/repartidor y Angular para comercio/administración siguen siendo los canales construidos.

## Hallazgos

| Brecha | Evidencia actual | Prioridad y cierre |
|---|---|---|
| Tarifas/cobertura al confirmar | ConfirmAsync comprobaba productos, apertura y cupón; no comparaba envío/servicio/comisión/ganancia ni cobertura de la ubicación actual del restaurante. | L0-01: exigir nueva cotización antes de consumir/reservar/cobrar cuando cambien condiciones. Mantener importes de confirmaciones previas. |
| Yape/Plin | Implementados cobro manual de plataforma, cuenta/QR configurables y congelados por pedido, verificación financiera, referencias únicas y devolución explícita. Modo manual sin tarjeta. Medios deshabilitados sin datos reales. | L0-02: configurar y probar QR con ambas billeteras, abonos/devoluciones reales y aceptación operativa. [Evidencia](billeteras-manuales.md). |
| Recuperación de compra | Web/Flutter conservan carrito y guardan intención por cuenta; recuperación por ID y reintento de la misma operación. Servidor impide otra compra con una pendiente. Vencimiento libera stock. | L0-03 implementado y probado con fallos simulados/reapertura. L0-06/08: repetir corte real de red/dispositivo y aceptación del flujo manual. |
| Entorno/proveedores | Se ha validado localmente con Docker, Mailpit y pagos sandbox. La pasarela sandbox rechaza usos fuera de Development; esto no prueba una integración real. | L0-04/05: HTTPS, secretos/persistencia, correo externo, medios habilitados y procedimientos de operación. |
| Android | APK debug/emulador y pruebas automatizadas; hay implementación optativa de GPS en segundo plano. Usuario dispone de Android físico. | L0-06: comprobar dispositivo, cámara, ubicación bloqueada, red, batería y firma; no sustituirlo por tests simulados. |
| Negocio/finanzas | Impuesto de cotización es cero; registrar una liquidación pagada no transfiere dinero. La plataforma cobrará Yape/Plin, pero falta detallar verificación y rendición. | L0-07: acordar impuestos/comprobantes, envío/comisión, liquidaciones del cobro centralizado, soporte y devoluciones. No asumir cumplimiento fiscal ni flujo bancario. |
| Aceptación | 1 de 44 funcionalidades con aceptación integral registrada; muchas disponen de implementación y evidencia parcial. La revisión de alcance de noviembre es histórica. | L0-08/L1-04: matriz de criterios por canal/rol con evidencia actual. El porcentaje de ACE no es el porcentaje de código. |
| Operación pública | Restauración local ensayada; faltan carga, alertas, recuperación y aceptación del piloto en infraestructura real. | L1-01/02: piloto limitado, métricas, respaldo real y reversión antes de abrir acceso general. |
| Presentación/canales | Diseño minimalista disponible, varias ampliaciones recientes sin revisión visual. Canal operativo del comercio tablet/móvil por aceptar. | L1-03: revisar recorridos finales y accesibilidad; no añadir extras antes de P0. |

## Secuencia y criterios

1. Cerrar seguridad de confirmación de compra (L0-01). Receptor ya elegido: plataforma. Después implementar y probar la compra manual Yape/Plin y recuperación (L0-02/03).
2. En paralelo, preparar dominio/servidor/correo y Android físico (L0-04/05/06), sin publicar ni invitar público durante la configuración.
3. Fijar participantes, cobertura, horarios, cupo y procedimientos financieros/soporte (L0-07); ensayar el recorrido completo del alcance de salida (L0-08).
4. Piloto limitado, correcciones, alertas/carga/recuperación y revisión de experiencia (L1). Abrir al público cuando los criterios estén comprobados, no por número de tareas o pruebas.

El TODO contiene identificadores, responsables funcionales y dependencias. No se compromete una fecha pública con datos pendientes. La estimación previa de semanas era orientativa; deberá revisarse tras inventario de infraestructura y primera aceptación del flujo manual.

## Recursos confirmados y pendientes

El usuario confirma Android y dominio temporal. Falta registrar URL/acceso DNS, modelo/versión Android y disponibilidad de servidor/SMTP. Debe aportar o preparar la cuenta/QR de Yape/Plin, responsable de verificación y participantes del piloto. Credenciales/configuración privada se mantienen fuera de Git. No se requiere cuenta de Mercado Pago para el alcance inicial seleccionado.

Fuentes oficiales consultadas para el flujo propuesto: [Yape: verificar un pago recibido](https://www.yape.com.pe/preguntas-frecuentes/yape-negocios/como-puedo-verificar-que-he-recibido-un-pago-por-yape), [Yape: obtener QR de negocio](https://www.yape.com.pe/preguntas-frecuentes/yape-negocios/como-obtengo-el-qr-de-yape-para-mi-negocio). Explican el QR y la verificación en la cuenta receptora; no acreditan una API ni que el QR elegido acepte ambas billeteras. Esa compatibilidad se comprueba con las cuentas del piloto.

## Primera corrección implementada: L0-01

Pricing.ConfirmAsync comprueba cobertura de destino y ubicación actual del restaurante, coincidencia de zona, ubicación/moneda original, mínimo y valores de envío, servicio, comisión y pago del reparto. Si cambian, rechaza con conflicto y exige una nueva cotización. No recalcula ni cobra silenciosamente otro importe. Conserva las comprobaciones existentes de productos, stock y cupón. El retorno idempotente de una cotización ya consumida ocurre antes de estas comprobaciones, conservando el contrato confirmado.

En el procesamiento asíncrono del checkout, el rechazo sucede antes de reservar stock y crear el pago. La prueba de esa saga verifica pedido cancelado, ausencia de pago y stock sin cambios; una nueva cotización contiene el importe actualizado. No equivale a devolución bancaria ni a implementación de billeteras manuales.

Diez casos nuevos en `CheckoutRevalidationTests.cs`: cinco cambios de tarifas, mínimo, ubicación, división de cobertura, rechazo antes de pago/stock y reintento confirmado. Primera ejecución de suite MVP/arquitectura: 74 de 75 aprobados; el caso restante tenía una expectativa incorrecta del test (la preparación de escenario deja el pedido aceptado, no solo confirmado). Se ajustó para comprobar conservación del estado previo y pasó en ejecución dirigida; no cambió el código productivo entre ambas ejecuciones. Reportes locales: `TestResults/launch-checkout.trx` y `TestResults/launch-checkout-replay.trx`. No se presenta la primera ejecución como completamente aprobada.

Ampliación posterior del mismo día: L0-02a/L0-03 implementados, con [billeteras configurables y recuperación](billeteras-manuales.md). Cuenta/QR concretos y operador pendientes de aportar; no se habilitan ni publican estos medios al público por implementar el código.
