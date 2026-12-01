# Afiliación del repartidor: Android y Administración

Validación local del 1 de diciembre de 2026, relacionada con REP-001 y ADM-001. Completa F1-04b; F1-04 conserva pendiente la comprobación final de descarga PDF de F1-04c. No constituye aceptación integral de esos dos requisitos ni del piloto.

## Implementación

- `GET /couriers/profile` devuelve únicamente el perfil del usuario autenticado: vehículo, estado, disponibilidad, documentos y motivo de revisión. Una cuenta sin solicitud recibe `profile: null`. No permite consultar perfiles ajenos por identificador.
- Perfil de Flutter consulta ese estado al abrirse y mediante Actualizar estado de afiliación. Muestra pendiente, aprobado, rechazado o suspendido, el motivo y cantidad de documentos. La decisión no depende del mensaje temporal de envío.
- Solicitud visible solo sin alta o tras rechazo. Cerrar sesión o perder autenticación limpia el perfil y el mensaje anterior.
- Reintentos concurrentes de una solicitud pendiente idéntica producen una sola alta y auditoría. Cambiar vehículo/documentos mientras está pendiente devuelve 409; ya no muestra éxito silencioso ignorando cambios. Duplicar documentos se rechaza.
- Una solicitud rechazada admite reenvío explícito con nuevos documentos y vuelve a pendiente, eliminando el motivo anterior. Aprobado/suspendido no se puede modificar ni reactivar enviando otra solicitud.

No se modificó el algoritmo de asignación. F3-03 conserva la brecha de compatibilidad de vehículo y preparación; no se inventaron límites operativos ni se declaró RN-008 cumplida.

## Recorrido por interfaces

Se inició el emulador PedidosYa-API33, API local de validación, frontend Angular y servicios locales existentes. SDK, Flutter, JDK, Gradle y temporales permanecieron en D. El controlador de Windows que había impedido la prueba anterior funcionó en este ensayo.

Se utilizó la identidad ficticia ya preparada `qa24b@mvp.test`, Repartidor QA 24, sin perfil de reparto al inicio. El acceso OTP se completó desde Android; el código se leyó por API de Mailpit local. No se enviaron mensajes a proveedores externos ni se guardaron tokens/códigos en Git.

1. Perfil mostró Sin solicitud de alta. Se eligió Bicicleta, se abrió la galería y se adjuntó la imagen sintética `qa-repartidor-24.png`, preparada en el ensayo anterior y expresamente sin validez de identificación.
2. Enviar solicitud mostró confirmación y Pendiente de revisión, con un documento. [Android pendiente](afiliacion-pendiente-android.png).
3. En Chrome, Administración/Participantes mostró el mismo repartidor pendiente. Revisar documento abrió la imagen de 900 × 500; se comprobó carga completa y se leyó su aviso de documento ficticio. [Revisión de imagen](afiliacion-documento-administracion.jpg).
4. Con motivo explícito, Aprobar cambió el estado administrativo a approved. Actualizar estado de afiliación en Android mostró Aprobado para repartir y el motivo. [Aprobación](afiliacion-aprobada-android.png).
5. Suspender desde Administración y consultar desde Android mostró Afiliación suspendida y el motivo temporal. [Suspensión](afiliacion-suspendida-android.png).
6. Aprobar de nuevo con motivo de reactivación y consultar desde Android mostró Aprobado para repartir. [Reactivación](afiliacion-reactivada-android.png).

Consulta final de solo lectura: `approved`, disponibilidad falsa, un documento y motivo de reactivación. El fixture queda sin recibir ofertas. Las revisiones anteriores de comercio están documentadas en F1-04a. El bloqueo de disponibilidad estando suspendido y su habilitación explícita después de reactivar se probaron por HTTP; en este recorrido Android se comprobaron estados, no GPS/disponibilidad.

## PDF: pendiente explícito

Se seleccionó Revisar documento del comercio ficticio Comercio QA afiliación visual, cuyo adjunto es `afiliacion-visual-demo.pdf`. Administración mostró Documento preparado para descarga. Eso no certifica que el archivo final se haya descargado correctamente.

El controlador de eventos de descarga agotó su espera y perdió la conexión con esa pestaña. Se recuperó la revisión en una pestaña nueva. La política automática del navegador rechazó abrir el gestor interno de descargas porque solo admite HTTP/HTTPS. Se detuvo esa comprobación, sin intentar eludirla. F1-04c permanece abierta; no se atribuye el bloqueo de la herramienta a un fallo demostrado de la aplicación.

## Validación repetible

**42 pruebas .NET aprobadas**, cero omitidas: cuatro nuevas de afiliación, 35 de integración MVP y tres de arquitectura. Informe local `TestResults/courier-onboarding.trx`; log `D:/Development/PedidosYa/temp/courier-onboarding.log`.

Los cuatro casos nuevos verifican reintentos concurrentes y cambio pendiente rechazado; propiedad de documentos/perfil y rechazo de adjuntos ajenos; aprobación/suspensión/reactivación con disponibilidad inicialmente falsa y decisiones prohibidas al propio repartidor; reenvío tras rechazo con limpieza del motivo anterior. Usan contenedores aislados.

**27 pruebas Flutter aprobadas**, incluyendo actualización de aprobado a suspendido/rechazado y ocultación del formulario. Análisis sin observaciones. APK compilado e instalado: `.artifacts/mobile/Delivery-emulator-profile-debug.apk`. Log de análisis, pruebas y compilación `D:/Development/PedidosYa/temp/courier-affiliation-apk.log`.

No hay cambios Angular en este avance. Continúan pendientes las excepciones de PIN/fotografía de F0-09, GPS en segundo plano, dispositivo físico, firma y proveedores del piloto. La revisión local no valida identidad legal ni vehículos reales.
