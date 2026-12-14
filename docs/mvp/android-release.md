# Preparación de firma Android

La variante release ya no usa automáticamente el certificado debug. Gradle exige las cuatro variables privadas siguientes y un almacén existente; debug continúa independiente de ellas:

- `DELIVERY_ANDROID_STORE_FILE`: ruta absoluta del almacén privado en D.
- `DELIVERY_ANDROID_STORE_PASSWORD`: contraseña del almacén.
- `DELIVERY_ANDROID_KEY_ALIAS`: alias del certificado.
- `DELIVERY_ANDROID_KEY_PASSWORD`: contraseña de la clave.

No introducir valores reales en Git ni en comandos compartidos. Inyectarlos desde el entorno privado del proceso. No se ha creado una identidad de firma definitiva: custodiar clave y copia protegida, definir responsable y recuperación antes de distribuir. La pérdida de esa identidad afecta a futuras actualizaciones. Configuración basada en la [guía oficial de Flutter](https://docs.flutter.dev/deployment/android).

Una vez disponibles las variables, ejecutar desde la raíz:

```powershell
./scripts/build-android-release.ps1 -ApiUrl https://api.dominio-real.pe -WebUrl https://dominio-real.pe -CheckOnly
./scripts/build-android-release.ps1 -ApiUrl https://api.dominio-real.pe -WebUrl https://dominio-real.pe
# Para generar AAB, añadir -Format appbundle.
```

Los dominios anteriores son ejemplos, no servicios configurados. El comando exige orígenes HTTPS sin localhost, credenciales, rutas, consultas ni fragmentos; pasa `ALLOW_HTTP=false`. El manifiesto release deshabilita tráfico HTTP. `CheckOnly` no verifica certificado/contraseña, conectividad ni legitimidad del dominio. Gradle valida la firma al compilar; las contraseñas no se pasan por argumentos ni se escriben a key.properties. Herramientas y cachés siguen en D mediante android-env.ps1.

Artefactos esperados: `clients/mobile/build/app/outputs/flutter-apk/app-release.apk` o `clients/mobile/build/app/outputs/bundle/release/app-release.aab`. No distribuir un artefacto antiguo tras una compilación fallida. Verificar certificado con apksigner antes de entregar un APK; comprobar versión y recorrido en dispositivo físico. El APK debug ya instalado no se sustituye automáticamente por una firma diferente.

## Evidencia y pendientes

Se verificaron 12 casos estructurales con `scripts/test-android-release.ps1`, sin conexiones ni claves reales. Gradle `:app:assembleRelease --dry-run` rechaza la ausencia de firma antes de ejecutar la compilación. La simulación debug comprueba que esta exigencia no bloquea desarrollo; no equivale a construir ni instalar un nuevo APK.

Pendientes: almacén/certificado definitivo, identidad applicationId (actual `com.example.delivery_mobile`), nombre/iconos definitivos, dominio desplegado y pruebas físicas. No se ha generado APK/AAB release ni publicado en tienda. L0-06 sigue abierto.
