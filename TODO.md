# TODO del MVP

Control de trabajo actualizado el 14 de diciembre de 2026. Fuente de alcance: las 44 funcionalidades con Entrega = MVP de la sección 7 del documento original, incluyendo las tres «Debería».

Una casilla marcada significa que la tarea concreta dispone de evidencia. No equivale a aceptación de todo su dominio ni a autorización de producción. Las funcionalidades de la última sección se marcan únicamente cuando su aceptación integral está documentada.

## Prioridad actual

Priorizar bloqueos de lanzamiento, recorridos completos y preparación del piloto. No ampliar funciones opcionales mientras existan bloqueos P0/P1. Conservar el código adicional ya construido sin presentarlo como avance del alcance obligatorio. Repetir pedido, por ejemplo, es adicional a la matriz original.

El usuario priorizó una primera salida en Perú con **Yape, Plin y efectivo**. Tarjeta se difiere de esa primera salida; PAG-001/003/005 no se marcan aceptadas por ese cambio. La matriz original de 44 funcionalidades permanece como línea base; un piloto de alcance reducido no equivale a completarla.

## Lanzamiento: orden de ejecución

Detalle de brechas, evidencia y criterios: [plan de lanzamiento](docs/mvp/brechas-lanzamiento.md). P0 bloquea el piloto con personas externas; P1 bloquea la apertura pública. Una excepción necesita quedar explícita en el alcance del piloto, con responsable y procedimiento.

### P0 · Antes del piloto externo

- [x] L0-00 Cambiar la prioridad de tandas de mejoras a cierre de brechas. Documentar alcance inicial Perú/Yape/Plin/efectivo, exclusiones y recursos disponibles; no declarar las 44 funcionalidades aceptadas.
- [x] L0-01 Revalidar tarifas, comisión, pago del reparto, mínimo, ubicación y cobertura actuales al confirmar una cotización; rechazar cambios sin recobrar ni modificar silenciosamente importes. Conservar reintentos de una cotización ya confirmada. Diez casos nuevos de integración verificados; [evidencia y límites](docs/mvp/brechas-lanzamiento.md#primera-corrección-implementada-l0-01). No acepta por sí sola el checkout completo ni proveedores reales.
- [ ] L0-02 Aceptar Yape/Plin manual con cuenta/QR reales **de la plataforma**, compatibilidad desde ambas billeteras, operador de verificación, referencias, vencimiento y devolución real. **Configuración real aplazada por el usuario**; ambos medios permanecen deshabilitados y sin datos. La implementación ya está disponible (L0-02a). Una captura del cliente no confirma abono.
- [x] L0-02a Implementar configuración por billetera en Administración → Finanzas (titular/cuenta/QR HTTPS/plazo/habilitación), destino congelado por compra, reporte del cliente separado de verificación financiera, referencia única por cuenta, recepción tardía sin reabrir, vencimiento/rechazo y devolución externa explícita auditada. Modo `Payments:Provider=manual` excluye tarjeta. [Uso, contratos y evidencia](docs/mvp/billeteras-manuales.md).
- [x] L0-02b Cola operativa paginada de Finanzas: filtros por estado/billetera/reporte del cliente, consulta de abonos y devoluciones finalizadas y prioridad de devoluciones seguida de vencimiento. Sustituye el límite visual de 200 registros; conserva autorización financiera y no interpreta el reporte como abono. [Detalle](docs/mvp/cola-billeteras.md). Aceptación visual y operación real pendientes.
- [x] L0-03 Implementar recuperación en web/Android: conservar carrito, persistir intención sin tokens por cuenta, recuperar pedido o reenviar exactamente la misma operación, impedir otra compra mientras haya una pendiente y liberar stock al vencer/rechazar. Prueba simulada de respuesta perdida y reapertura recupera el mismo pedido sin otro POST ni vaciar carrito. El ensayo de red/dispositivo/proveedor real permanece en L0-06/08; el carrito se conserva deliberadamente incluso tras confirmar y puede vaciarse explícitamente.
- [ ] L0-04 Configurar servidor piloto, dominio y HTTPS; verificar cookies/proxy, secretos privados, persistencia PostgreSQL/documentos/claves, backups y separación de datos DEMO. Sandbox existente no se presenta como pago real; configurar habilitación explícita de medios de la salida inicial.
- [x] L0-04a Comprobador estructural de configuración privado y sin salida de secretos, plantilla vacía y pruebas negativas. Soporte optativo de proxy de confianza por IP explícita, un salto y encabezados simétricos; no reenvía Host ni confía en proxies arbitrarios. No despliega ni verifica DNS/certificados/volúmenes reales. [Preparación local](docs/mvp/preparacion-piloto.md).
- [x] L0-04b Preparar Compose independiente del piloto con proxy HTTPS, red y volúmenes propios, sin puertos DB/Redis/API publicados, sin Mailpit/sandbox, modo manual y trabajador activo. Generador de configuración privada con claves distintas, directorio protegido y rechazo de sobrescritura. Contrato Compose/prevalidación verificados con datos sintéticos; conexión real, HTTPS/SMTP, privilegios mínimos y respaldo siguen pendientes. [Procedimiento](docs/mvp/despliegue-piloto.md).
- [ ] L0-05 Configurar SMTP y remitente verificado; OTP real de registro/ingreso/recuperación, demoras, reenvío explícito, expiración, límites y cierre de sesiones desde web/Android. Proveedor y DNS pendientes; no basta Mailpit.
- [x] L0-05a Completar acceso OTP Android: correo congelado por solicitud, espera normalizada por correo, reenvío explícito sin replay, cambio de correo, caducidad, seis dígitos/autofill y conservación de solicitud tras código incorrecto. Maneja 429/Retry-After y respuesta incierta sin reutilizar desafío anterior. SMTP externo permanece pendiente.
- [ ] L0-06 Conectar Android físico disponible, compilar con firma de distribución y completar compra/reparto, cámara/PIN, GPS en primer/segundo plano, pantalla bloqueada, permisos, caída de red y parada de ubicación. AVD no sustituye estas pruebas. Revisar retención de posición de disponibilidad además del historial GPS.
- [x] L0-06a Eliminar técnicamente ubicación/zona de disponibilidad tras 24 horas y desactivar disponibilidad obsoleta bajo bloqueo de asignación. Conserva asignación aceptada y seguimiento de entrega por separado. Política de retención y pruebas físicas siguen pendientes de aceptación; no acredita cumplimiento normativo.
- [x] L0-06b Quitar firma debug automática del modo release y exigir almacén privado mediante variables de entorno. Comando de compilación HTTPS con prevalidación y manifiesto release sin HTTP; 12 comprobaciones estructurales y rechazo Gradle sin firma. No crea certificado ni genera distribución definitiva. [Procedimiento y pendientes](docs/mvp/android-release.md).
- [x] L0-06c Instalar APK debug en Android físico M2101K6G/Android 13, verificar enlace USB/API y conservar sesión tras detener/reabrir Delivery. Ingreso informado por usuario y pantalla autenticada observada. Resto del recorrido físico y firma definitiva pendientes. [Evidencia](docs/mvp/android-fisico.md).
- [x] L0-06d Comprobar navegación de repartidor/cliente, consulta de saldo, lectura GPS ya autorizada, dirección ficticia, catálogo/producto/carrito y cotización/confirmación en efectivo en teléfono físico. Recuperación tras perder túnel USB comprobada. Fallo de cierre del formulario corregido y cancelación repetida satisfactoriamente en L0-06e. [Evidencia y límites](docs/mvp/android-fisico.md#segundo-bloque-físico).
- [x] L0-06e Repetir cancelación con motivo/confirmación e historial en APK corregido; crear/consultar soporte ficticio; adjuntar imagen QA desde selector nativo, enviar afiliación, aprobar por API con operador QA y observar aprobación en teléfono. Activar disponibilidad con GPS real y pausarla, confirmando available=false por API. No acepta asignación/retiro/entrega, cámara, permisos rechazados ni GPS en segundo plano. [Evidencia](docs/mvp/android-fisico.md#repetición-del-16-de-diciembre-de-2026).
- [ ] L0-07 Definir operación del piloto: restaurante/repartidor/soporte, distritos y horarios, límites de pedidos, cobro de envío/comisión, rendición de efectivo, liquidaciones y devoluciones. Acordar impuestos/comprobantes y publicar políticas/contacto; no inferir tratamiento fiscal ni transferencias automáticas.
- [ ] L0-08 Ejecutar recorrido de salida inicial con cuentas separadas: compra, verificación de pago manual, cocina, asignación, retiro, entrega, rechazo/cancelación, soporte y cierre financiero. Registrar criterio/evidencia por funcionalidad aplicable; resolver faltantes P0 antes de invitar usuarios externos.

### P1 · Antes de abrir al público

- [ ] L1-01 Piloto limitado con participantes y cupo acordados; registrar incidencias, tiempos de confirmación Yape/Plin, pedidos perdidos, entregas y saldos. Corregir fallos antes de ampliar acceso.
- [ ] L1-02 Verificar alertas y recuperación de Outbox/pagos manuales/OTP, métricas y trazas sin datos sensibles; carga con umbrales acordados y respaldo/restauración en el entorno real.
- [x] L1-02a Panel operativo de solo lectura en Auditoría: mensajes pendientes/reintentados/agotados, antigüedad de cola, pagos vencidos sin procesar y devoluciones pendientes. Señales técnicas con umbral configurable, sin payload ni cuentas; habilitación del trabajador no equivale a heartbeat. [Uso y límites](docs/mvp/estado-operativo.md). Alertas externas y ensayo real siguen pendientes.
- [ ] L1-03 Revisar UI, accesibilidad y mensajes de error de los recorridos finales, incluyendo verificación manual del pago y consulta de soporte. Incorporar datos/fotos reales autorizados y decidir canal del comercio en tablet/móvil.
- [ ] L1-04 Cerrar aceptación funcional del alcance de salida, riesgos/exclusiones, responsable operativo y procedimiento de reversión. Las ACE de tarjeta diferidas permanecen abiertas en el MVP original. No asignar fecha pública hasta disponer de evidencia del piloto.

### Recursos que debe aportar el usuario

Disponibles declarados: **Android físico y dominio temporal** (URL, versión Android y acceso DNS aún no registrados). Confirmar/preparar:

- [ ] INS-01 Dominio base confirmado: me365.store; faltan acceso DNS, servidor/IP con Docker y persistencia, acceso de despliegue y HTTPS. Propuesta de subdominio delivery.me365.store pendiente de confirmar; no alterar el servicio raíz existente. Dimensionar antes de contratar si no existe.
- [ ] INS-02 Cuenta Yape/Plin receptora **de la plataforma**, titular visible, QR y responsable de verificar abonos (modelo de cobro ya elegido). Probar ambas billeteras con el QR real. Credenciales en entorno privado, no en Git.
- [ ] INS-03 Proveedor SMTP, remitente y acceso DNS para verificarlo. El correo debe llegar a destinatarios externos.
- [ ] INS-04 Android, cable USB y depuración USB; identificar modelo/versión y preparar firma de distribución.
- [ ] INS-05 Restaurante, repartidor, responsable de soporte, cobertura/horarios y cupo del piloto; nombre comercial, contacto, políticas y definición de comprobantes/transferencias.

Mercado Pago deja de ser requisito de la primera salida solicitada. Su integración existente queda diferida para tarjeta; las credenciales de tarjeta no bloquean implementar el pago manual seleccionado.

| Fase | Estado | Responsable funcional | Criterio de cierre |
|---|---|---|---|
| F0 Flujo base y excepciones | Validación parcial completada | Desarrollo y QA | Evidencia disponible y excepciones restantes identificadas |
| F1 Operación entre roles | En curso | Desarrollo y QA | Sesiones aisladas, permisos y actualizaciones en vivo comprobados |
| F2 Finanzas y compensaciones | Pendiente de aceptación completa | Desarrollo, QA y Finanzas | Importes reconciliados y reintentos sin duplicados |
| F3 Revisión de alcance | En curso | Producto y Desarrollo | Diferencias resueltas y 44 funcionalidades aceptadas |
| F4 Piloto y operación | Pendiente | Operaciones, QA y Producto | Entorno piloto, dispositivos, proveedores y recuperación verificados |

Los responsables indican la función requerida; todavía no se han asignado personas ni fechas de entrega.

## F0 Flujo base y excepciones

- [x] F0-01 Solución modular, PostGIS/Redis y pruebas de arquitectura/integración disponibles.
- [x] F0-02 Compra y preparación desde cliente/comercio web. [Evidencia](docs/mvp/aceptacion-web-cliente-comercio.md).
- [x] F0-03 Retiro, ruta, GPS sintético, entrega Android, valoración web y cierre sandbox. [Evidencia](docs/mvp/android-local.md).
- [x] F0-04 PIN incorrecto sin renovación/reenvío automático y bloqueo tras cinco intentos.
- [x] F0-05 Ofertas vencidas rechazadas y eliminadas de la interfaz.
- [x] F0-06 Recuperación de sesión ante fallos temporales y consulta tras respuesta perdida, con pruebas simuladas.
- [x] F0-07 Incidencia con devolución o continuación; permisos de soporte y cierre financiero idempotente, con pruebas de integración.
- [x] F0-08 Acceso a soporte desde el detalle del repartidor y confirmación de envío, con prueba de interfaz simulada.
- [ ] F0-09 Repetir las excepciones críticas en el emulador contra la API, incluyendo fotografía y límite de PIN.
- [x] F0-09a Probar cinco PIN incorrectos de retiro y entrega desde Android y completar la entrega mediante galería con el PIN vacío. Contadores, cierre, evidencia y captura sandbox comprobados. [Evidencia y límites](docs/mvp/android-pin-fotografia.md).
- [ ] F0-09b Completar en Android las excepciones de oferta vencida, sesión y soporte/incidencia; repetir el PIN correcto después del bloqueo desde la interfaz (cubierto actualmente por integración).
- [x] F0-10 Verificar pérdida de respuesta durante la rotación de refresh y definir recuperación segura: sin reintento automático, rechazo definitivo limpia la sesión, nuevo OTP y renovación compartida entre llamadas concurrentes. Pruebas de integración y móvil aprobadas; no equivale a corte físico de red. [Evidencia](docs/mvp/validacion-local.md#recuperación-tras-perder-la-respuesta-de-renovación).

## F1 Operación entre roles

- [x] F1-01 Verificar consultas HTTP concurrentes con sesiones separadas de cliente, comercio, repartidor, soporte y tercero ajeno; aislamiento de PIN, revocación de permisos y cierre de una sesión sin afectar otras. [Evidencia](docs/mvp/validacion-local.md#sesiones-independientes-y-control-por-rol).
- [x] F1-02 Cliente, comercio y soporte en navegadores aislados, con repartidor Android: pedido completo desde compra hasta cierre sandbox, con actualización en vivo y caso atendido por el operador. [Evidencia](docs/mvp/validacion-local.md#recorrido-simultáneo-por-interfaces).
- [x] F1-03 Recuperar estado y marcador GPS producidos durante interrupción real del canal SignalR mediante proxy local de prueba, sin actualizar manualmente. Se mantienen las pruebas de aislamiento y reconexión anteriores. [Evidencia](docs/mvp/validacion-local.md#compra-reconexión-y-reembolsos-por-interfaz).
- [x] F1-03c Mostrar estado de conexión, recuperar seguimiento manualmente tras agotar reintentos y automáticamente tras reinicio de API; coalescer eventos sin perder la lectura final y aislar conexiones retiradas. Ocho pruebas de seguimiento y validación visual aprobadas. [Evidencia](docs/mvp/validacion-local.md#recuperación-del-seguimiento-web).
- [x] F1-03b Verificar cambios en vivo entre comercio, cliente y Android: aceptación, preparación, retiro, ruta, ETA y cierre. La reconexión con cambios de estado y GPS se completó posteriormente en F1-03. [Evidencia](docs/mvp/validacion-local.md#recorrido-simultáneo-por-interfaces).
- [x] F1-03a Verificar el transporte SignalR con WebSockets reales de integración: suscripción autorizada, aislamiento de pedidos, baja, resuscripción y eliminación de una sesión cerrada. [Evidencia](docs/mvp/validacion-local.md#tiempo-real-con-websockets).
- [ ] F1-04 Ejecutar alta/revisión documental, suspensión y reactivación desde sus interfaces. Comercio y repartidor comprobados, incluida revisión de imagen; resta verificar archivo PDF descargado (F1-04c).
- [x] F1-04b Enviar alta y adjuntar imagen ficticia desde Android, revisar imagen y aprobar/suspender/reactivar desde Administración; repartidor consulta cada estado y motivo persistidos. [Evidencia](docs/mvp/afiliacion-repartidor.md).
- [ ] F1-04c Verificar archivo PDF final descargado desde Administración. Se observó preparación de descarga; el controlador agotó espera y la política del navegador bloqueó el gestor interno. No se considera aprobada. [Detalle](docs/mvp/afiliacion-repartidor.md#pdf-pendiente-explícito).
- [x] F1-04a Crear comercio, adjuntar documento ficticio, enviar afiliación, aprobar, suspender y reactivar desde web; propietario confirma estado aprobado. [Evidencia](docs/mvp/validacion-local.md#afiliación-y-reasignación-desde-web).
- [x] F1-05 Oferta aceptada/rechazada en Android, reasignación previa al retiro y bloqueo posterior por Administración, con evidencia acumulada F1-02/F1-05b/F1-05c y prueba actual del rechazo tardío. [Evidencia](docs/mvp/validacion-local.md#compra-reconexión-y-reembolsos-por-interfaz).
- [x] F1-05c Rechazar desde Android una oferta sintética tras revisar su detalle; desaparición de la oferta y auditoría confirmadas. El bloqueo posterior al retiro se completó en F1-05. [Evidencia](docs/mvp/validacion-local.md#ofertas-informadas-en-android).
- [x] F1-05b Reasignar antes del retiro desde Administración y comprobar auditoría; cerrar el pedido ficticio desde la misma interfaz. [Evidencia](docs/mvp/validacion-local.md#afiliación-y-reasignación-desde-web).
- [x] F1-05a Verificar rechazo y nueva oferta, aceptación concurrente idempotente, reasignación autorizada antes del retiro, revocación del acceso anterior, bloqueo posterior y aislamiento GPS por API/eventos. [Evidencia](docs/mvp/validacion-local.md#reasignación-y-privacidad-de-ubicación).
- [x] F1-06 Solicitud abierta desde Android, atendida y resuelta por el operador en Chrome, y resolución consultada por el repartidor tras reiniciar la app. [Evidencia](docs/mvp/validacion-local.md#respuesta-de-soporte-visible-en-android).

- [x] F1-07 Ocultar PIN al terminar la entrega y corregir el error de GPS tardío tras el cierre; regresiones automatizadas aprobadas.

## UI y UX

### Implementación operativa del comercio

- [x] IMP-COM-01 Recepción automática de pedidos cada 10 segundos mientras el portal está visible, aviso de nuevos pedidos confirmados, actualización del detalle abierto, estado de actualización y recuperación al volver a la pestaña/conexión. Sin solicitudes concurrentes de sondeo ni resultados anteriores aplicados tras una acción o cambio de sucursal. Implementado y compilado; aceptación visual tablet/móvil pendiente F3-02.
- [x] IMP-COM-02 Editor de horarios por día, días cerrados y hasta tres turnos diarios, con validación de superposición y cierre a medianoche. Conserva los turnos existentes al editar, sin convertir toda la semana a un horario único. Implementado y compilado; aceptación integral COM-003 pendiente.
- [x] IMP-COM-03 Guardado rápido de stock entero y pausa/reactivación desde tarjetas con endpoint parcial, permisos y auditoría; pausar conserva stock/precio y una venta concurrente impide guardar stock obsoleto. Limpia edición, equipo, detalle y saldos al cambiar de sucursal. Compilación web, 13 regresiones web existentes y prueba específica de inventario aprobadas; aceptación visual e integral COM-006 pendiente.
- [x] IMP-COM-04 Plazo de aceptación disponible en lista/detalle y cuenta regresiva con referencia horaria del servidor. El backend comprueba el vencimiento bajo bloqueo antes de aceptar, incluso sin ejecución previa del proceso de cancelación; conserva reintentos de una aceptación ya realizada. Aceptación integral COM-007 pendiente.
- [x] IMP-COM-05 Cola de cocina por urgencia de aceptación y antigüedad, vista previa de productos/adicionales y acciones rápidas de aceptar, preparar y marcar listo. Bloquea operaciones si la cola lleva 30 segundos sin actualizar; consulta estado tras una respuesta incierta y conserva la clave de la intención para reintento explícito. La intención se conserva solo durante la sesión de la página.
- [x] IMP-COM-06 Cancelación manual con motivo obligatorio y confirmación explícita; conserva auditoría y compensación existentes del backend. Verificación visual de los nuevos controles pendiente, sin cerrar COM-007 ni F3-02 por compilación.
- [x] UX-11 Carga diferida de Comercio/Administración al entrar en cada sección, con estados de carga/error. Paquete inicial de producción de 426,93 kB; desaparece el aviso previo de superar 500 kB. Persisten avisos CommonJS de los proveedores existentes.

Validación del bloque de cocina del 2 de diciembre: compilación Angular, 15 comprobaciones web y 53 pruebas .NET de integración MVP/arquitectura aprobadas. Informe local: `TestResults/kitchen-operations.trx`. No sustituye la revisión visual ni la aceptación del piloto.

- [x] UX-01 Primera etapa minimalista: portada gastronómica, búsqueda simplificada, filtros desplegables y navegación activa; comercio separado en Pedidos, Carta y Configuración, con estados y filtros por etapa. Compilación y comprobación visual en escritorio y ancho móvil de 390 px. [Evidencia](docs/mvp/validacion-local.md#primera-etapa-de-ui-y-ux).
- [x] UX-02 Carrito y checkout adaptables, resumen de importes y seguimiento rediseñados; compra web sandbox confirmada y resultado completado observado. Acciones de comercio/reparto preparadas por API en este ensayo. [Evidencia](docs/mvp/validacion-local.md#compra-reconexión-y-reembolsos-por-interfaz).
- [x] UX-03 Separar Administración en Pedidos, Participantes, Soporte, Finanzas, Configuración y Auditoría, filtradas por permisos; navegación comprobada por interfaz y prueba de permisos aprobada. [Evidencia](docs/mvp/validacion-local.md#administración-por-áreas).
- [x] UX-05 Aplicar base visual minimalista en Flutter y separar navegación de cliente (Explorar/Carrito/Pedidos) y repartidor (Entregas/Ganancias/Perfil); análisis y 20 pruebas aprobadas, APK instalado y navegación revisada en el emulador. [Evidencia](docs/mvp/validacion-local.md#presentación-minimalista-en-la-app-flutter).
- [ ] UX-04 Incorporar fotografías propias de los comercios, revisar accesibilidad integral y validar con usuarios del piloto.
- [x] UX-06 Reenvío OTP explícito con espera por correo y cambio de correo sin reenvío automático (ID-001). [Validación](docs/mvp/acceso-cuenta-direcciones.md).
- [x] UX-07 Recuperación de acceso y consulta/cierre individual de sesiones web (ID-002). Revocación entre dispositivos comprobada por HTTP. [Validación](docs/mvp/acceso-cuenta-direcciones.md).
- [x] UX-08 Historial y retiro de consentimiento obligatorio con confirmación, desactivación y cierre de sesiones; CSRF y protección del último administrador (ID-005). [Validación](docs/mvp/acceso-cuenta-direcciones.md).
- [x] UX-09 Editar direcciones sin duplicar identificador, cancelar y aislar por propietario; auditoría solo de eliminaciones efectivas (CLI-001). [Validación](docs/mvp/acceso-cuenta-direcciones.md).
- [x] UX-10 Cobertura explícita sin resultados obsoletos, rangos y pruebas PostGIS de bordes/huecos/superposición (CLI-002). [Validación](docs/mvp/acceso-cuenta-direcciones.md).
- [x] UX-12 Gestión de direcciones en Flutter: crear, editar, seleccionar y eliminar con confirmación; GPS opcional con alternativa manual por coordenadas. Comprueba cobertura antes de guardar y mantiene el ID al editar o reintentar una respuesta incierta. El identificador de una dirección nueva se conserva durante la pantalla de edición, sin prometer persistencia después de cerrar la app.
- [x] UX-13 Filtros de catálogo en cliente móvil: categoría, distancia, precio máximo en PEN, valoración y tiempo estimado; limpiar/aplicar filtros y comprobación de cobertura sin conservar resultados anteriores ante error. Usa los contratos existentes del backend.
- [x] UX-14 Cambiar o gestionar el destino invalida cotización e intención de checkout, cierra el catálogo previo y vuelve a consultar cobertura. Si se elimina la dirección elegida, selecciona otra guardada o exige elegir una antes de cotizar. Revisión visual Android y aceptación integral CLI-001/002/003 pendientes.

Bloque móvil del 2 de diciembre: análisis sin observaciones, 36 pruebas Flutter aprobadas y APK debug actualizado e instalado en el emulador. Se cubren edición sin GPS, bloqueo fuera de cobertura, reintento con ID estable, confirmación de eliminación, envío de filtros e invalidación de resultados. No acredita permisos/GPS de dispositivo físico ni revisión visual nativa.

## Cinco funciones de carta y pausas del comercio: 13 de diciembre de 2026

- [x] IMP-COM-07 Filtrar productos cargados por nombre/descripción sin distinguir tildes, categoría, disponibilidad y falta de stock; contador, estado vacío y limpieza de filtros. Se reinician al cambiar de sucursal.
- [x] IMP-COM-08 Duplicar un producto como borrador independiente con opciones nuevas, stock cero y venta pausada. No publica hasta guardar; la creación usa un ID estable durante el borrador para evitar productos duplicados al reintentar una respuesta perdida.
- [x] IMP-COM-09 Editar o quitar variantes/adicionales conservando el ID al editar, con validación de precios/límites y reglas consistentes para todas las opciones del mismo grupo. Permite cancelar edición; exige resolverla antes de guardar el producto.
- [x] IMP-COM-10 Vista previa del borrador con descripción, imagen HTTPS opcional, alérgenos declarados, disponibilidad, cantidad y opciones; valida grupos y calcula total orientativo sin publicar ni comprar.
- [x] IMP-COM-11 Pausa de pedidos de 1–1440 minutos y reanudación con motivo obligatorio y vigencia visible. Endpoint parcial autorizado y auditado evita sobrescribir horarios, ubicación, mínimo o preparación; conserva el plazo de la intención durante un reintento manual en la página. No cancela pedidos aceptados.

Acceso: Comercio → Carta / Pedidos. [Implementación, verificación y límites](docs/mvp/carta-pausas-comercio.md). Revisión visual y aceptación integral COM-003/004/005/006 pendientes.

## Cinco funciones móviles: 3 de diciembre de 2026

- [x] MOB-01 Editar el nombre del perfil desde Mi cuenta, con validación, persistencia y lectura posterior. Disponible para cliente y repartidor.
- [x] MOB-02 Consultar sesiones/dispositivos y cerrar otra sesión con confirmación. Nuevo GET autenticado `/identity/session` identifica la sesión actual; no permite confundirla con otra al revocar. La sesión actual se cierra mediante el control principal existente.
- [x] MOB-03 Consultar solicitudes de soporte propias, filtrar por pedido, leer respuestas y enviar mensajes en casos abiertos/en investigación. Actualización periódica con pantalla abierta; casos resueltos/cerrados de solo lectura. Ante envío incierto conserva el borrador y pide revisar la conversación; no reenvía automáticamente ni promete idempotencia de notas.
- [x] MOB-04 Consultar historial de estados del pedido desde cliente/repartidor, con etapa legible, fecha local y motivo registrado; permisos conservados en el endpoint existente.
- [x] MOB-05 Cancelar pedidos del cliente en pago pendiente/confirmado, con motivo y confirmación. El servidor decide la ventana válida. Conserva clave de intención mientras permanece en la página y consulta estado tras respuesta incierta; descarta lecturas antiguas del seguimiento para que no reviertan el estado visible.

Validación: análisis Flutter sin observaciones, 43 pruebas móviles y 24 de identidad/backend aprobadas (`TestResults/mobile-session-metadata.trx`). APK debug actualizado e instalado en el emulador: `.artifacts/mobile/Delivery-emulator-five-functional-debug.apk`. Las cinco tareas tienen comprobación automatizada; la revisión visual de las nuevas pantallas y la aceptación integral de sus funcionalidades permanecen pendientes.

## Catálogo y carrito móvil: 13 de diciembre de 2026

- [x] MOB-06 Detalle móvil de producto con descripción, foto HTTPS con alternativa si falla y alérgenos declarados por el comercio. No incorpora fotografías nuevas de los restaurantes ni cierra UX-04.
- [x] MOB-07 Selección de variantes/adicionales agrupados, límites mínimos/máximos, reemplazo de opción exclusiva y total orientativo por cantidad; no permite añadir sin cumplir opciones obligatorias. Precio/stock se vuelven a validar en el servidor.
- [x] MOB-08 Cantidad al añadir, agrupación de líneas con opciones iguales, controles de unidades en carrito y límite agregado de stock por producto entre variantes. Guarda en servidor antes de sustituir el estado local; invalida cotización al intentar cambiar el carrito.
- [x] MOB-09 Recuperar carrito guardado al entrar en cliente y mediante actualización explícita. Conserva productos/opciones no disponibles para revisión. Si una respuesta de guardado es incierta, exige leer el carrito guardado antes de calcular o ir al pago; no reenvía la operación automáticamente.
- [x] MOB-10 Vaciar carrito con confirmación y persistir el vacío antes de retirar líneas de pantalla; la eliminación individual también conserva el estado local si el servidor rechaza o no confirma el cambio.

Análisis Flutter sin observaciones y 47 pruebas aprobadas. APK debug compilado e instalado en el emulador: `.artifacts/mobile/Delivery-emulator-product-cart-debug.apk`. Se verificaron límites de selección, total por cantidad, stock compartido, agrupación sin mutar el carrito original y recuperación tras respuesta perdida. Aceptación visual del nuevo detalle/configurador y cierre integral de CLI-005/006 pendientes.

## Cinco funciones móviles de privacidad: 13 de diciembre de 2026

- [x] MOB-11 Activar o retirar comunicaciones comerciales con la versión publicada y recargar el historial tras guardar; no desactiva la cuenta.
- [x] MOB-12 Consultar los últimos 100 consentimientos con tipo, versión, aceptación/retiro y fecha local desde Mi cuenta → Privacidad y seguridad.
- [x] MOB-13 Cerrar todas las sesiones, incluido el móvil actual, con confirmación y regreso al ingreso OTP.
- [x] MOB-14 Retirar términos o privacidad con selección de tipo, texto RETIRAR y confirmación de la desactivación. Conserva la sesión ante un rechazo explícito del servidor, incluida la protección del último administrador.
- [x] MOB-15 Cerrar y anonimizar el perfil con texto CERRAR y confirmación final; conserva el historial operativo según el contrato existente del backend.

Las acciones sensibles se envían una sola vez. Una respuesta incierta cierra las credenciales locales y pide verificar el estado sin afirmar éxito en el servidor. Al finalizar la sesión se retiran las pantallas privadas y se detiene el seguimiento. Las escrituras de credenciales están serializadas: un refresh antiguo no puede restaurar una sesión cerrada ni borrar un ingreso OTP posterior. Evidencia y límites: [privacidad móvil](docs/mvp/privacidad-movil.md). La aceptación visual Android e integral ACE-ID-005 permanece pendiente.

## Cinco funciones móviles de poscompra: 13 de diciembre de 2026

- [x] MOB-16 Consultar detalle del pedido original: productos, cantidades, adicionales, destino y desglose de subtotal, descuento, envío, servicio, impuestos, propina y total; no se presenta como comprobante tributario.
- [x] MOB-17 Consultar método, estado, importe cobrado y reembolsado, con actualización explícita y recuperación independiente de errores. No confirma un abono bancario.
- [x] MOB-18 Valorar restaurante y repartidor con controles de estrellas (1–5) y comentario opcional de hasta 1000 caracteres; habilitado después de entrega y tras comprobar que no existe valoración.
- [x] MOB-19 Consultar la valoración persistida con fecha y comentario, sin edición. Nuevo GET privado por propietario; primer envío conservado y una sola auditoría aun con peticiones concurrentes. Ante respuesta perdida consulta lo guardado sin reenviar.
- [x] MOB-20 Repetir pedido reemplazando carrito solo tras confirmación y validación de productos, opciones y stock agregado actuales. Recupera carrito desde servidor e invalida cotización; exige recalcular precios/cobertura antes de pagar. Respuesta incierta bloquea repetición y permite consultar lo guardado.

Entrada: Pedidos → seleccionar pedido → Detalle, pago y valoración. [Implementación y límites](docs/mvp/poscompra-movil.md). Pendientes: revisión visual Android y aceptación integral CLI-005/006/010 y PAG-004.

## Cinco funciones de jornada del repartidor: 13 de diciembre de 2026

- [x] MOB-21 Pausar recepción de nuevas asignaciones sin GPS ni consulta de cobertura. POST propio e idempotente, auditado una vez por cambio; conserva ofertas previas y entregas aceptadas. Disponible también desde el botón principal tras recuperar una jornada activa.
- [x] MOB-22 Consultar disponibilidad, zona y última posición persistidas; actualizar ubicación/zona comprobando cobertura antes de activar. Recupera disponibilidad al restaurar sesión o ingresar con OTP. Advierte si la posición tiene más de dos minutos; no equivale a seguimiento continuo en segundo plano.
- [x] MOB-23 Consultar entregas finalizadas propias (entregadas, devueltas y canceladas), paginadas por fecha/ID, con recuperación de error sin perder páginas. Índice de consulta; las entregadas ya no aparecen entre las activas.
- [x] MOB-24 Abrir registro de entrega de solo lectura con comercio, productos/adicionales, método, total original y acceso al historial de estados; sin acciones operativas ni PIN. El servidor conserva sus controles de acceso.
- [x] MOB-25 Filtrar movimientos de ganancias por tipo y últimos 7/30 días, con cantidad y neto firmado de la selección. Se explicita el límite de los últimos 200 movimientos y que el neto filtrado no es el saldo disponible.

Accesos desde Entregas: Zona y disponibilidad / Entregas finalizadas; desde Ganancias: Filtrar movimientos de ganancias. [Evidencia y límites](docs/mvp/jornada-repartidor.md). Revisión visual y aceptación integral REP-002/010 pendientes.

## Cinco funciones de gestión de promociones: 13 de diciembre de 2026

- [x] IMP-PRO-01 Consultar hasta 200 cupones por búsqueda de código y habilitación, con vigencia, financiación y condiciones visibles; recarga explícita desde Administración → Configuración.
- [x] IMP-PRO-02 Editar fechas, mínimo, porcentaje, tope, límites y financiación de un cupón existente, conservando ID, código, alcance e historial de usos. Los pedidos confirmados conservan sus importes originales; las compras futuras revalidan condiciones.
- [x] IMP-PRO-03 Pausar/reactivar con confirmación y motivo, mediante endpoint parcial autorizado e idempotente que comparte bloqueo con la reserva de cupos. No cambia fechas/límites ni cancela descuentos confirmados.
- [x] IMP-PRO-04 Crear cupones globales o restringidos a una sucursal mediante selector autorizado por promociones, sin exigir permisos de configuración. Código/alcance inmutables después de crear; guardado por ID estable durante el borrador y conflicto legible si el código ya existe.
- [x] IMP-PRO-05 Consultar cupos ocupados, liberados y restantes, junto al límite total y por cliente. Los ocupados incluyen reservas/confirmaciones, no se presentan como ventas finalizadas; nuevos índices apoyan consultas y validación por cliente.

[Evidencia y límites](docs/mvp/gestion-cupones.md). Revisión visual y aceptación integral PRO-001 pendientes; no supone aceptación de acuerdos de financiación del piloto.

## Cinco funciones operativas de soporte: 13 de diciembre de 2026

- [x] IMP-SUP-01 Cola con filtros de casos activos/resueltos/cerrados/SLA vencido, asignados a mí/sin asignar, asunto/pedido y prioridad por vencimiento. Indica que filtra los últimos 200 casos cargados; recarga explícita.
- [x] IMP-SUP-02 Tomar/liberar casos abiertos mediante asignación propia atómica, sin robar casos de otros operadores. Reintentos del mismo estado no repiten auditoría. Al resolver se conserva el responsable actual bajo bloqueo, sin borrarlo por un formulario desactualizado.
- [x] IMP-SUP-03 Responder desde Administración con borrador y operación estable por caso/mensaje. PUT idempotente conserva un solo mensaje e historial ante concurrencia o respuesta perdida; una operación con contenido distinto se rechaza. Mensajes nuevos bloqueados tras resolución/cierre.
- [x] IMP-SUP-04 Adjuntar imagen/PDF propio a un caso abierto, hasta 20 evidencias, con validación del archivo en el servidor. Separa subida y vínculo; tras fallo del vínculo permite reintentarlo sin subir otra copia. Vista de imagen disponible en la sección de soporte.
- [x] IMP-SUP-05 Historial autorizado de apertura, asignación/liberación, mensajes, evidencias y cambios de estado; últimos 200 eventos con fecha/actor. Registra cambios nuevos sin reconstruir historia anterior.

Entrada: Administración → Soporte. [Evidencia y límites](docs/mvp/soporte-operativo.md). Revisión visual y aceptación integral ADM-006 pendientes; no se acredita una revisión visual de descargas PDF.

## F2 Finanzas y compensaciones

- [x] F2-01 Probar devolución parcial y total tras captura sandbox, reintentos concurrentes, auditoría única, conflicto de clave y reversión contable sin duplicados. [Evidencia](docs/mvp/validacion-local.md#reembolsos-tras-captura).
- [x] F2-02 Devolución parcial y total por Administración/pedido y caso de soporte, límite visible y saldo actualizado. Permisos de roles limitados comprobados por HTTP; la revisión visual usa administrador ficticio. [Evidencia](docs/mvp/validacion-local.md#compra-reconexión-y-reembolsos-por-interfaz).
- [x] F2-03 Probar conciliación con discrepancias, consultas repetidas y webhooks duplicados/tardíos mediante adaptador de pruebas; sandbox nunca se presenta como verificación bancaria. La pasarela real continúa en F4-04. [Evidencia](docs/mvp/validacion-local.md#conciliación-y-notificaciones-duplicadas).
- [x] F2-04 Ejecutar rendición de efectivo, cierre de liquidación y referencia externa mediante integración: reintentos concurrentes, límite de deuda y auditoría sin duplicados. Registrar pago no ejecuta transferencia. [Evidencia](docs/mvp/validacion-local.md#rendición-liquidaciones-y-cupones).
- [x] F2-05 Validar financiación de cupón por comercio/plataforma, comisión, propina, incentivo idempotente y reembolso posterior a liquidación pagada sin editar historia. [Evidencia](docs/mvp/validacion-local.md#rendición-liquidaciones-y-cupones).
- [ ] F2-06 Acordar tratamiento de impuestos, comprobantes y procedimiento de transferencia; un registro manual no ejecuta un pago bancario.
- [x] F2-07 Detalle de liquidación por comercio, Administración y repartidor Android: movimientos incluidos en el cierre, ajustes positivos/negativos, suma neta frente al importe liquidado y fecha/referencia del registro de pago. Nuevo GET `/settlements/{id}` con permisos por cuenta y páginas de hasta 100 movimientos; los ajustes posteriores permanecen fuera del cierre anterior. Índice para consultar las líneas del cierre. Al cambiar participante se limpia el detalle anterior. No ejecuta ni verifica transferencias.

Bloque de liquidaciones del 13 de diciembre: 55 pruebas .NET MVP/arquitectura y 49 Flutter aprobadas; compilación Angular y 15 regresiones web aprobadas. Informe local `TestResults/settlement-details.trx`. APK actualizado e instalado en el emulador: `.artifacts/mobile/Delivery-emulator-settlement-details-debug.apk`. La revisión visual de las nuevas pantallas y la aceptación integral COM-010/REP-010/PAG-006 siguen pendientes.

## F3 Alcance y aceptación

- [x] F3-01 Consolidar revisión de límites y diferencias. [Revisión](docs/mvp/revision-alcance.md).
- [ ] F3-02 Decidir canal operativo del restaurante para tablet/móvil y verificar la solución acordada.
- [x] F3-03 Implementar política por sucursal de vehículos, unidades, radio y plazo de oferta; una entrega activa, reserva pendiente, ranking por preparación y revalidación automática/manual. Capacidad física y parámetros del piloto no se infieren. [Criterios, pruebas y límites](docs/mvp/asignacion-vehiculo-preparacion.md).
- [ ] F3-04 Definir GPS con pantalla bloqueada/segundo plano y verificar privacidad y retención.
- [x] F3-04a Implementar modo Android optativo con servicio de ubicación y notificación persistente, permiso de notificaciones y bloqueo si están deshabilitadas. Inicio desde una entrega abierta; parada al cambiar de pedido, cerrar sesión, completar entrega o interrumpirse el flujo. Revalidación del pedido antes de cada envío, sin cola de ubicaciones en disco ni envíos simultáneos; recuperación de errores temporales y parada tras dos minutos sin confirmar el estado. No reinicia automáticamente después de que el sistema cierre la app.
- [ ] F3-04b Verificar notificación, permisos y seguimiento con pantalla bloqueada en Android físico/API 33 y 36, pérdida prolongada de red y restricciones de batería. Aceptar política de retención: el backend elimina el historial de posiciones de entregas de más de 24 horas; revisar también la última ubicación de disponibilidad del repartidor. La implementación existente no constituye aceptación normativa. iOS en segundo plano permanece pendiente si se incluye en el piloto.
- [ ] F3-05 Precisar notificaciones del lanzamiento: correo, push y/o SMS, y aceptarlas en los canales elegidos.
- [x] F3-05a Centro de avisos web con contador de no leídas, filtros, lectura individual y lote explícito; actualización cada 20 segundos con pestaña visible y recuperación al volver o recuperar conexión. Muestra los últimos 100 avisos.
- [x] F3-05b Bandeja Flutter compartida por cliente y repartidor, accesible desde la campana; filtros, lectura individual/lote, deslizar para actualizar, reintento y sondeo con la pantalla abierta, detenido en segundo plano. Análisis y 31 pruebas Flutter aprobados; APK actualizado e instalado en el emulador. Revisión visual nativa pendiente.
- [x] F3-05c Endpoint de lectura por lote limitado a 100 IDs y a la cuenta autenticada; no modifica avisos nuevos fuera del lote y conserva fecha de lectura ante reintentos. Integración de permisos/idempotencia aprobada. Estas tareas implementan avisos internos; push/SMS y proveedores del piloto siguen pendientes en F3-05/F4-04.
- [x] F3-06 Mostrar restaurante, distancias aproximadas, ganancia y efectivo por cobrar antes de aceptar; sin dirección del cliente. API y Flutter verificados, APK instalado y oferta revisada en emulador. [Evidencia](docs/mvp/validacion-local.md#ofertas-informadas-en-android).
- [x] F3-07 Consolidar trazabilidad de las 20 RN con fuente, código/pruebas, excepciones de alcance y brechas explícitas. La matriz no acepta reglas aún incompletas ni resuelve decisiones de Producto/Finanzas. [Matriz](docs/mvp/reglas-negocio.md).
- [ ] F3-08 Cerrar las 44 funcionalidades de la matriz inferior con criterios y evidencia; no marcar por la existencia de un endpoint.

## F4 Piloto y operación

- [ ] F4-01 Probar Android físico, cámara, ubicación, permisos, batería y pérdida de conexión.
- [ ] F4-02 Crear paquete firmado con claves propias; validar iOS si forma parte del piloto.
- [ ] F4-03 Configurar entorno piloto con HTTPS, secretos privados y permisos mínimos.
- [ ] F4-04 Verificar pasarela y webhooks, SMTP y proveedor de mapas en el entorno piloto.
- [ ] F4-05 Probar alertas, trazas y métricas de fallos de pedido, Outbox y pagos.
- [x] F4-06 Ejecutar ensayo local aislado de respaldo/restauración: 89 tablas, 19 documentos, claves y configuración privada; hashes y balance contable verificados. Repetir recuperación de aplicación y permisos en el piloto. [Procedimiento y límites](docs/mvp/respaldo-restauracion.md).
- [ ] F4-07 Evaluar carga y capacidad del piloto con umbrales acordados.
- [ ] F4-08 Producto, Operaciones y Finanzas aceptan el piloto con riesgos y alcance explícitos.

## Aceptación integral de las 44 funcionalidades

La [trazabilidad](docs/mvp/trazabilidad.md) relaciona código y contratos. Estas casillas permanecen abiertas hasta registrar criterios, evidencia, resultado y excepciones aceptadas para cada funcionalidad.

### Identidad

- [ ] ACE-ID-001 Registro y OTP (Debe).
- [ ] ACE-ID-002 Inicio y recuperación de sesión (Debe).
- [x] ACE-ID-003 Roles y permisos (Debe). [Aceptación local y criterios](docs/mvp/aceptacion-id-003.md).
- [ ] ACE-ID-005 Gestión de consentimiento y cuenta (Debe).
### Cliente

- [ ] ACE-CLI-001 Direcciones y geolocalización (Debe).
- [ ] ACE-CLI-002 Validación de cobertura (Debe).
- [ ] ACE-CLI-003 Búsqueda y filtros (Debe).
- [ ] ACE-CLI-005 Catálogo y detalle de producto (Debe).
- [ ] ACE-CLI-006 Carrito y totales (Debe).
- [ ] ACE-CLI-007 Checkout y confirmación (Debe).
- [ ] ACE-CLI-008 Seguimiento en tiempo real (Debe).
- [ ] ACE-CLI-010 Calificaciones (Debería).
### Comercio

- [ ] ACE-COM-001 Afiliación y validación (Debe).
- [ ] ACE-COM-002 Cadenas y sucursales (Debe).
- [ ] ACE-COM-003 Horarios y pausas (Debe).
- [ ] ACE-COM-004 Menús, categorías y productos (Debe).
- [ ] ACE-COM-005 Variantes y adicionales (Debe).
- [ ] ACE-COM-006 Precio, stock y disponibilidad (Debe).
- [ ] ACE-COM-007 Gestión operativa del pedido (Debe).
- [ ] ACE-COM-010 Reportes y liquidaciones (Debe).
### Reparto

- [ ] ACE-REP-001 Alta y documentos (Debe).
- [ ] ACE-REP-002 Disponibilidad y zona (Debe).
- [ ] ACE-REP-003 Oferta y aceptación (Debe).
- [ ] ACE-REP-004 Asignación automática básica (Debe).
- [ ] ACE-REP-005 Navegación y llegada (Debe).
- [ ] ACE-REP-006 PIN de retiro (Debe).
- [ ] ACE-REP-007 GPS y seguimiento (Debe).
- [ ] ACE-REP-008 Prueba de entrega (Debe).
- [ ] ACE-REP-010 Ganancias e incentivos (Debe).
### Pagos

- [ ] ACE-PAG-001 Pago con tarjeta (Debe).
- [ ] ACE-PAG-002 Pago en efectivo configurable (Debería).
- [ ] ACE-PAG-003 Tokenización segura (Debe).
- [ ] ACE-PAG-004 Reembolso parcial o total (Debe).
- [ ] ACE-PAG-005 Conciliación de pasarela (Debe).
- [ ] ACE-PAG-006 Comisiones y liquidaciones (Debe).
### Promociones

- [ ] ACE-PRO-001 Cupones básicos (Debería).
### Administración

- [ ] ACE-ADM-001 Gestión de participantes (Debe).
- [ ] ACE-ADM-002 Zonas y polígonos de cobertura (Debe).
- [ ] ACE-ADM-003 Tarifas y comisiones (Debe).
- [ ] ACE-ADM-004 Monitoreo global de pedidos (Debe).
- [ ] ACE-ADM-005 Intervención y reasignación (Debe).
- [ ] ACE-ADM-006 Casos, SLA y evidencias (Debe).
- [ ] ACE-ADM-007 Parámetros y feature flags (Debe).
- [ ] ACE-ADM-008 Auditoría (Debe).

## Cómo mantener el control

En cada avance, actualizar las tareas afectadas, enlazar evidencia o pruebas y anotar el siguiente paso. Si una tarea se divide, conservar su identificador y añadir tareas nuevas. No marcar una fase completa mientras existan tareas de cierre abiertas.

La aceptación de cada ACE debe registrar: criterio comprobado, canal/rol, entorno, prueba o evidencia, resultado, fecha y desviaciones aceptadas. Las pruebas repetibles se versionan; tokens, PIN, secretos, archivos de sesión y datos privados permanecen fuera de Git.
