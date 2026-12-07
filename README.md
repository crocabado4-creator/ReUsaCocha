# ReUsa Cocha

Marketplace para comprar y vender equipos electrónicos usados en Cochabamba. Los anuncios solo llegan al catálogo después de que un moderador revisa la evidencia de propiedad.

## Equipo y responsabilidades

| Integrante | Responsabilidad |
|---|---|
| Rocabado Medrano Carlos Alejandro | Configuración Flutter y GitHub; modelo de datos; formulario de publicación; autenticación; revisión de propiedad e integración. |
| Brian Luis Aranibar Condori | Categorías y catálogo; filtros por categoría y precio; ficha del equipo; solicitudes de compra y reportes. |

Tablero Trello: [ReUsa Cocha — MVP](https://trello.com/invite/b/6b1067a2c98358f386c3ff21/ATTI6e87a47a6f36b54c5c6ad9199b9c68b9618FC84D/reusa-cocha)

## Funciones

- Registro, inicio y cierre de sesión con Firebase Authentication. Publicar, solicitar compras y reportar anuncios requiere una cuenta.
- Catálogo Firestore en vivo, búsqueda, filtros por categoría y rangos de precio, detalle, foto y ubicación aproximada en Cochabamba (Centro, Cala Cala o Tiquipaya).
- Publicación con categoría, precio, condición, descripción, foto y referencia del comprobante privado. Cada anuncio y su evidencia se guardan juntos en Firestore como `pending`.
- Panel para moderadores (`moderator: true` en el custom claim) que permite consultar el comprobante privado y aprobar el anuncio. El catálogo solo muestra anuncios aprobados.
- Solicitudes de compra que el vendedor puede aceptar o rechazar; el vendedor puede marcar el equipo vendido al concretar la entrega. Los usuarios pueden reportar anuncios.
- Caché local: SQLite en Android y almacenamiento local del navegador en Flutter Web; Firestore es el origen compartido entre dispositivos.
- Mapa OpenStreetMap con atribución visible.
- Carga de fotos a Cloudinary cuando se configura un preset unsigned; nunca se incluye la API secret en Flutter. Sin configuración se usa una imagen JPEG comprimida en Firestore para desarrollo.

## Tecnologías

Flutter y Dart; `go_router`; Firebase Authentication; Cloud Firestore; SQLite (`sqflite`) en Android; `shared_preferences` en Web; `flutter_map` y OpenStreetMap; Cloudinary Upload API.

La estructura separa la interfaz (páginas/widgets), el acceso de datos (`lib/data/listing_repository.dart`) y servicios externos (`lib/services`). La navegación tiene cuatro destinos principales: catálogo, mapa, publicar y cuenta, además de las vistas de detalle y moderación.

## Preparar Firebase y Cloudinary

1. Instala Flutter estable, Android Studio/Android SDK y JDK 21. El wrapper del proyecto usa Gradle 8.14. Para Web, instala Chrome.
2. En Firebase Authentication, habilita Correo/contraseña. La autenticación anónima ya no se usa para publicar.
3. Despliega las reglas actualizadas de Firestore antes de probar escrituras:

   ```powershell
   firebase deploy --only firestore:rules --project reusa-cocha
   ```

4. Para moderación, asigna el custom claim `moderator: true` a una cuenta desde un entorno administrativo confiable. No lo asignes desde la app.
5. Para subir fotos a Cloudinary, crea un preset unsigned con restricciones de formato/tamaño y configura el nombre de nube y el preset al ejecutar. El preset es público; no agregues una API secret a la app:

   ```powershell
   flutter run --dart-define=CLOUDINARY_CLOUD_NAME=tu_nube --dart-define=CLOUDINARY_UPLOAD_PRESET=tu_preset
   ```

   Sin esos valores, la aplicación conserva la opción de imagen JPEG dentro del documento Firestore (máximo 150 KiB).

## Ejecutar

Desde la carpeta que contiene `pubspec.yaml`:

```powershell
flutter pub get
flutter devices
flutter run
```

Para Chrome:

```powershell
flutter run -d chrome
```

Para compilar una APK de prueba:

```powershell
flutter build apk --debug
```

## Trello y evidencia de contribuciones

Usa las listas **Pendiente**, **En proceso**, **En revisión**, **Terminado** y **Bloqueado**. Cada tarjeta debe tener una tarea comprobable, responsable, criterio de aceptación y enlace al commit o PR. Tarjetas sugeridas:

| Tarjeta | Responsable | Criterio de aceptación |
|---|---|---|
| Modelo, rutas y autenticación | Carlos | Cuatro destinos navegan; registro, inicio y cierre de sesión funcionan. |
| Publicación y revisión de propiedad | Carlos | Formulario validado; comprobante privado; anuncio pendiente oculto hasta aprobación. |
| Persistencia Firestore y caché local | Carlos | Crear/leer en nube y leer caché local en la plataforma correspondiente. |
| Catálogo, categorías, filtros y detalle | Brian | Solo aparecen aprobados; búsqueda y filtro categoría/precio funcionan. |
| Mapa OpenStreetMap | Brian | Anuncios aprobados aparecen con atribución visible. |
| Solicitud de compra y reportes | Brian | Comprador envía solicitud; vendedor acepta/rechaza; reporte se registra. |
| Integración, README y demostración | Todo el equipo | Recorrido MVP y aportes individuales demostrables. |

## Pruebas para el informe final

Registra el resultado real de cada prueba durante la demostración; no marques como aprobada una prueba que no se haya ejecutado.

| Prueba | Pasos | Resultado esperado | Resultado observado |
|---|---|---|---|
| Publicación y revisión | Publicar con cuenta; comprobar que queda pendiente; abrir comprobante con moderador; aprobar. | No visible antes de aprobar; visible en el catálogo después. | Pendiente de ejecución por el equipo. |
| Filtros y persistencia | Abrir catálogo, buscar equipo y filtrar categoría/precio; cerrar y reabrir con red temporalmente no disponible. | Filtros coinciden; la caché local muestra los últimos anuncios descargados. | Pendiente de ejecución por el equipo. |
| Compra y reporte | Enviar solicitud como comprador; aceptarla o rechazarla como vendedor; registrar un reporte. | Estados se guardan en Firestore y el anuncio reportado queda identificable para moderación. | Pendiente de ejecución por el equipo. |

## Entrega

La entrega del sprint incluye este repositorio y README, el enlace al tablero, informe final de hasta tres páginas, demostración en vivo y/o video, y enlaces individuales a commits/PR. Añade en el informe las URLs de commit de cada integrante y resultados observados de las tres pruebas. No publiques contraseñas, API secrets ni comprobantes de propiedad.
