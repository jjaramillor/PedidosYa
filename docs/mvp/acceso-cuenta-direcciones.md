# Acceso, cuenta y direcciones

Avance local del 1 de diciembre de 2026. Cinco tareas vinculadas a ID-001, ID-002, ID-005, CLI-001 y CLI-002; no equivale a aceptación integral de esas funcionalidades ni del piloto.

| Tarea | Implementación y evidencia |
|---|---|
| UX-06 · OTP | Reenvío explícito, espera por correo normalizado y cambio de correo que limpia código/desafío sin enviar otro. API con `retryAfterSeconds`. En web se observó Reenviar en 60 s deshabilitado y espera conservada al cambiar formulario. HTTP verifica espera y conservación del desafío ante rechazo. |
| UX-07 · Recuperación y sesiones | Recuperación accesible desde ingreso, consulta y cierre individual de sesiones; identifica Este navegador sin exponer tokens. Recuperación OTP y consulta comprobadas por web. Revocación de acceso previo y aislamiento de otra cuenta comprobados por HTTP. |
| UX-08 · Consentimientos | Historial con versión/fecha; retiro de términos o privacidad con confirmación RETIRAR. Desactiva, revoca sesiones y borra cookies tras éxito. Privacidad retirada por web. HTTP verifica ambos tipos, CSRF, versión inválida, otro dispositivo y último administrador. |
| UX-09 · Direcciones | Edición/cancelación manteniendo identificador; cobertura al guardar. Alta y edición web; HTTP verifica propiedad, coordenadas inválidas y auditoría única de eliminación efectiva. |
| UX-10 · Cobertura | Consulta explícita con nombre de zona; descarta resultado al cambiar coordenadas, valida rangos y tolera campos vacíos en mapa. Web prueba cobertura/fuera de zona. PostGIS prueba bordes, huecos, inactivas y menor zona superpuesta. |

## Recorrido web

Angular `http://localhost:4200`, API `http://localhost:8080`, PostGIS/Redis y Mailpit local. Se iniciaron Docker Desktop y los tres contenedores existentes de validación. Sin instalaciones nuevas ni correos a proveedores externos.

Cuenta ficticia nueva `qa-cuenta-20261201@mvp.test`, Cuenta QA diciembre. Registro OTP completado leyendo Mailpit; códigos y tokens no se versionan. Se observó espera de reenvío conservada al cambiar formulario.

Coordenadas sintéticas `-12.0464, -77.0428` mostraron Zona QA 7d170163. Cambiar longitud a cero retiró el aviso anterior y consultar mostró fuera de cobertura. Se restauró longitud, se guardó Casa QA diciembre y se editó a Oficina QA diciembre, referencia Recepción ficticia, conservando una sola dirección. [Captura](cuenta-direcciones-cobertura.jpg).

Se cerró sesión y se completó recuperación con otro OTP. La lista mostró actual y anterior cerrada. Como la anterior se había cerrado voluntariamente, la revocación de un dispositivo aún activo se verifica por HTTP, no se atribuye a esta observación visual. [Sesiones e historial](cuenta-sesiones-consentimientos.jpg).

Se retiró Privacidad escribiendo RETIRAR. La interfaz confirmó desactivación y cierre de sesiones. [Resultado](cuenta-consentimiento-retirado.jpg). Consulta final de solo lectura: `deactivated`, cero sesiones sin revocar, una dirección ficticia. No se eliminó la cuenta ni se alteraron permisos ajenos.

## Contratos y límites

- Nuevo `POST /identity/browser/withdraw-consent`: solo retiro de términos/privacidad, sesión y CSRF. Delega en transacción existente y conserva protección del último administrador; solo borra cookies tras éxito.
- `GET /identity/browser/status` añade identificador de sesión únicamente autenticado. La web renueva acceso antes de identificarla; no expone JWT ni refresh tokens.
- La espera OTP es orientativa, en memoria por correo, no persiste al recargar. La API sigue imponiendo espera e intentos. Un reenvío fallido no sustituye el desafío visible.
- Cerrar sesión limpia modo registro y aceptación local de políticas. Dirección ajena/inexistente conserva respuesta indistinguible; solo borrar realmente genera `address.deleted`.
- La cobertura corresponde a coordenadas consultadas. Guardar y cotizar revalidan; una zona puede cambiar después de consultar.

## Pruebas

**41 identidad/cuenta aprobadas**, cero omitidas: 23 Épica 1, diez identidad y ocho nuevas `AccountCustomerIntegrationTests`. Informe `TestResults/account-customer-controls-final.trx`. Dos fallos iniciales del reloj del fixture se corrigieron liberando solo las fechas de espera de desafíos en su base de pruebas, sin emitir JWT futuros; se repitió el conjunto completo. No se cambiaron límites del entorno de desarrollo.

**38 regresión MVP/arquitectura aprobadas**, cero omitidas (`TestResults/account-controls-mvp-regression.trx`). **13 web aprobadas**, compilación Angular de producción aprobada con avisos CommonJS existentes de Mercado Pago/Leaflet. Logs en `D:/Development/PedidosYa/temp/`: `account-customer-controls-final.log`, `account-controls-mvp-regression.log`, `account-controls-web-tests.log` y `account-controls-web-build.log`. Pruebas con contenedores aislados, sin modificar la base compartida.

Flutter no se ejecutó: no hay cambios móviles. F1-04, excepciones Android, accesibilidad integral, proveedores del piloto y aceptación de funcionalidades completas siguen pendientes.
