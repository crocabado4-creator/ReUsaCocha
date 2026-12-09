# ReUsa Cocha

Marketplace para comprar y vender equipos electrónicos usados en Cochabamba. Los anuncios solo llegan al catálogo después de que un superUsuario revisa la evidencia de propiedad.

## Equipo y responsabilidades

| Integrante | Responsabilidad |
|---|---|
| Rocabado Medrano Carlos Alejandro | Configuración Flutter y GitHub; modelo de datos; formulario de publicación; autenticación; revisión de propiedad e integración. |
| Brian Luis Aranibar Condori | Categorías y catálogo; filtros por categoría y precio; ficha del equipo; solicitudes de compra y reportes. |

Tablero Trello: [ReUsa Cocha — MVP](https://trello.com/invite/b/6b1067a2c98358f386c3ff21/ATTI6e87a47a6f36b54c5c6ad9199b9c68b9618FC84D/reusa-cocha)

## Funciones

- Registro, inicio y cierre de sesión con Firebase Authentication. Publicar, solicitar compras y reportar anuncios requiere una cuenta.
- Catálogo Firestore en vivo, búsqueda, filtros por categoría y rangos de precio, detalle, foto y ubicación aproximada en Cochabamba (Centro, Cala Cala o Tiquipaya).
- Publicación con categoría, precio, condición, descripción, foto y evidencia privada de propiedad. Cada anuncio y su evidencia se guardan juntos en Firestore como `pending`.
- Panel de revisión para el rol `superUsuario`. Permite ver la evidencia, aprobar, pedir correcciones o rechazar. El vendedor consulta el motivo privado y puede editar y reenviar los anuncios con corrección solicitada. El catálogo solo muestra anuncios aprobados.
- Solicitudes de compra que el vendedor puede aceptar o rechazar; el vendedor puede marcar el equipo vendido al concretar la entrega. Los usuarios pueden reportar anuncios.
- Caché local: SQLite en Android y almacenamiento local del navegador en Flutter Web; Firestore es el origen compartido entre dispositivos.
- Mapa OpenStreetMap con atribución visible.
- Firestore almacena las fotos nuevas como JPEG de hasta 150 KiB por imagen. La foto pública va en `listings/{id}.imagenURL`. El comprobante, la serie, el IMEI y el motivo privado van en `revisionesPropiedad/{id}`.

## Tecnologías

Flutter y Dart; `go_router`; Firebase Authentication; Cloud Firestore; SQLite (`sqflite`) en Android; `shared_preferences` en Web; `flutter_map` y OpenStreetMap.

La estructura separa la interfaz (páginas/widgets), el acceso de datos (`lib/data/listing_repository.dart`). La navegación tiene cuatro destinos principales: catálogo, mapa, publicar y cuenta, además de las vistas de detalle y moderación.

## Preparar Firebase y asignar el rol

1. Abre el proyecto `reusa-cocha` en Firebase Console y comprueba que usa el plan Spark. En **Authentication → Sign-in method**, habilita **Correo electrónico/contraseña**.
2. Verifica que exista la base `(default)` en **Firestore Database**. Si falta, créala. Firestore crea las colecciones operativas con la primera escritura.
3. Revisa `firestore.rules` y ejecuta `firebase deploy --only firestore:rules --project reusa-cocha` desde la carpeta del proyecto. En **Firestore Database → Reglas**, comprueba que las reglas publicadas coincidan.
4. En **Authentication → Users**, busca la cuenta revisora y copia su UID.
5. En **Firestore Database → Datos**, abre o crea la colección `roles`. Usa el UID como ID del documento y agrega el campo `role` de tipo cadena con valor `superUsuario`.
6. Inicia sesión con esa cuenta y abre **Cuenta → Panel de revisión**. Con una cuenta vendedora, verifica que el botón quede oculto y que la ruta `/#/revision` muestre el mensaje de acceso restringido.

## Ejecutar y comprobar

Desde la carpeta del proyecto:

```powershell
flutter pub get
flutter doctor -v
flutter devices
flutter run -d chrome
flutter run -d emulator-5554
```

Usa el ID Android que indique `flutter devices`. Si Flutter muestra Java 25, configura JDK 21 con `flutter config --jdk-dir="C:/ruta/al/jdk-21"` y confirma la ruta en `flutter doctor -v`. El wrapper usa Gradle 8.14.

```powershell
flutter analyze
flutter test
flutter build web
firebase emulators:exec --only auth,firestore --project demo-reusa-cocha "node test/firestore_rules.mjs && node test/firestore_rules.mjs --reject"
```

Para probar las pantallas con datos locales, inicia `firebase emulators:start --only auth,firestore --project demo-reusa-cocha` en otra terminal. Luego ejecuta:

```powershell
flutter run -d chrome --dart-define=FIREBASE_EMULATORS=true
flutter run -d emulator-5554 --dart-define=FIREBASE_EMULATORS=true --dart-define=FIREBASE_HOST=10.0.2.2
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
