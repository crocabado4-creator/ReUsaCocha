# ReUsa Cocha

Android y Web comparten Flutter, Dart y el proyecto Firebase `reusa-cocha`.
La app usa Firebase Authentication con correo y contraseña y guarda los
anuncios y las imágenes en Cloud Firestore. El flujo es compatible con Spark.

## Ejecutar

```sh
flutter pub get
flutter devices
flutter run -d <id-android>
flutter run -d chrome
```

Para Android usa JDK 21 con el Gradle del proyecto. Si Flutter selecciona otra
versión, indica la ruta de tu JDK con `flutter config --jdk-dir <ruta-al-jdk-21>`.
Si ejecutas `gradlew.bat` directamente desde `android/`, configura `JAVA_HOME`
en esa terminal para apuntar al mismo JDK. Gradle 8.14 con Java 25 puede fallar
al evaluar Kotlin DSL y mostrar únicamente `25.0.2`.

## Cuentas y moderación

**Usuario** reúne las funciones de comprador y vendedor. El catálogo es
público. Publicar, reportar, comprar y gestionar solicitudes requiere iniciar
sesión. Los términos se muestran y aceptan al crear una cuenta; no aparecen
durante los inicios de sesión posteriores. Firestore registra la versión y la
fecha de aceptación al registrarse.

El catálogo inicia filtrado por Cochabamba, permite buscar por texto, categoría,
precio y departamento, y ofrece una vista de mapa OpenStreetMap con radio de
búsqueda configurable. En **Mi cuenta** están las conversaciones, el perfil,
las preferencias de ubicación y el rango. Los anuncios pueden pausarse,
retirarse o marcarse como vendidos; los vendidos siguen visibles con su estado.
Las conversaciones solo son visibles para comprador y vendedor. Los reportes
incluyen texto y una captura JPEG privada que revisa el SuperUsuario.

La recuperación empieza con una solicitud que aparece en la pestaña
**Recuperación** del panel. Cuando el SuperUsuario la aprueba, la persona debe
consultar su código y solicitar el enlace de restablecimiento de Firebase. El
cambio de contraseña se confirma en el correo registrado; la app no almacena
contraseñas ni códigos de restablecimiento en Firestore.

**SuperUsuario** tiene acceso al panel desde **Mi cuenta**. Revisa el anuncio
y el comprobante, aprueba, pide correcciones, rechaza o retira publicaciones,
resuelve reportes, suspende o reactiva cuentas y puede editar los términos.
No puede publicar ni editar anuncios propios. El panel permite consultar los
anuncios de cada vendedor. La suspensión bloquea las operaciones de la cuenta.
Para sacar un anuncio del catálogo, usa **Retirar del catálogo** en el panel.
El panel muestra todos los anuncios al abrir, con los pendientes primero.
**Por revisar** reúne las publicaciones que esperan una decisión.

Para habilitar el flujo en el proyecto remoto, activa **Correo electrónico y
contraseña** en Firebase Authentication y despliega [firestore.rules](firestore.rules)
desde una cuenta autorizada. La fuente de rol principal es `roles/{uid}`. Para
una cuenta de SuperUsuario, el administrador del proyecto guarda el campo
`role` de tipo cadena con el valor `superUsuario`.
Firestore solo permite al titular consultar su documento de rol. Registrarse
desde la app concede el rol Usuario.

Si una cuenta carece de documento en `roles`, Firestore sigue admitiendo el
*custom claim* `role: 'superusuario'`. También admite el claim histórico
`moderator: true` si la cuenta carece del claim `role`. Una cuenta nueva
debe aceptar los términos durante el registro.

Para compatibilidad con las cuentas ya creadas, el campo `role` admite
`superUsuario`, `SuperUsuario`, `superusuario` y `Superusuario`.

Si al iniciar sesión la app muestra **Firebase bloqueó el acceso al perfil**,
verifica que el proyecto conectado use las reglas de este repositorio. Las
reglas anteriores no incluían los perfiles de `usuarios`. Para publicar las
reglas en `reusa-cocha` desde una cuenta autorizada, ejecuta:

```powershell
firebase.cmd deploy --only firestore:rules --project reusa-cocha
```

## Probar con datos ficticios

Inicia Authentication y Firestore Emulator desde la raíz del proyecto:

```sh
firebase.cmd emulators:start --only auth,firestore --project demo-reusa-cocha
```

En otra terminal, carga los anuncios, reportes y solicitudes de la demostración:

```sh
node tool/seed_demo.mjs
```

| Cuenta local | Correo |
| --- | --- |
| Usuario | `usuario@reusacocha.example.test` |
| SuperUsuario | `superusuario@reusacocha.example.test` |
| Comprador | `comprador@reusacocha.example.test` |

La contraseña de estas cuentas del emulador es `ReusaDemo12345`. Los usuarios
de la demostración tienen los términos aceptados y contenido para explorar.
La secuencia de carga usa únicamente Firebase Emulator en esta computadora.

Ejecuta la app con el host del emulador correspondiente:

```sh
flutter run -d chrome --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1
flutter run -d <id-emulador-android> --dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2
node test/firestore_rules.mjs
node test/firestore_rules.mjs --reject
flutter test
```

La prueba Node crea vendedores, compradores y SuperUsuarios ficticios.
El SuperUsuario de cada ejecución figura en el panel de Authentication Emulator
(`http://127.0.0.1:4000/auth`) como `superusuario-<marca-de-tiempo>@example.test`
con contraseña `Ficticia-12345`. Para probar manualmente el flujo:

1. Registra un vendedor ficticio y acepta los términos. Abre **Nuevo anuncio**, completa los campos,
   elige dos imágenes ficticias y marca la declaración de propiedad. Envía el
   anuncio y verifica **Pendiente** en **Mi cuenta**. En Android, carga las
   imágenes de prueba en el dispositivo para que aparezcan en la galería.
2. Cierra sesión y entra como SuperUsuario con una cuenta distinta de la del
   vendedor. En **Mi cuenta**, abre el panel de SuperUsuario y selecciona
   el anuncio pendiente. Comprueba la foto, el contenido y el comprobante.
   Pulsa **Pedir correcciones** e introduce un motivo.
3. Entra como vendedor, lee el motivo y pulsa **Corregir**. Actualiza los
   datos, reafirma la declaración y reenvía. El anuncio vuelve a **Pendiente**.
4. Entra como SuperUsuario y aprueba la versión reenviada. El vendedor ve
   **Aprobado** y el catálogo muestra el equipo incluso sin iniciar sesión.
   Repite con otro anuncio y usa **Rechazar** con motivo para comprobar el
   estado **Rechazado**.
5. Entra como comprador y envía una solicitud desde la ficha. Como vendedor,
   abre **Solicitudes de compra → Recibidas** y acepta. Después de acordar
   la entrega, marca el equipo como vendido y consulta el estado como comprador.
6. Reporta otro anuncio aprobado desde su ficha. Abre el reporte en el panel de
   SuperUsuario y retira el anuncio. Comprueba que desaparece del catálogo.

## Contrato de Firestore

El catálogo público debe incluir el filtro por estado en la consulta:

```dart
final aprobados = FirebaseFirestore.instance
    .collection('listings')
    .where('estado', isEqualTo: 'approved')
    .snapshots();

// En cada documento: Listing(doc.id, doc.data()).
```

`listings/{id}` conserva `titulo`, `descripcion`, `imagenURL`,
`propietarioUid` y `estado`. Los anuncios nuevos también llevan `id`
(igual al ID del documento), `categoria`, `marca`, `modelo`, `condicion`,
`precioCentavos`, `creadoEn`, `actualizadoEn` y `version`. Los sellos
de tiempo vienen del servidor. La decisión añade `revisadoEn` y `revisadoPor` y las
decisiones que lo requieren incluyen `motivoRevision`. El modelo
[Listing](lib/listing.dart) admite documentos previos sin los campos nuevos.

Las categorías son **Herramientas**, **Electrónica**, **Electrodomésticos**
y **Otros**. El catálogo anterior usaba texto libre para el título y
carecía de un catálogo de categorías. El precio es un entero de centavos
de boliviano. Para mostrar la foto, usa `decodeListingPhoto` e
`Image.memory`. El JPEG del equipo admite hasta 150 KiB antes de Base64.

`revisionesPropiedad/{id}` guarda el JPEG del comprobante (hasta 450 KiB),
la declaración de propiedad y los campos opcionales completos `serial` e
`imei`. Solo el vendedor dueño y el SuperUsuario pueden leerlo.
El alta y el reenvío guardan ambos documentos juntos. Las ediciones vuelven a revisión. Firestore
crea las colecciones con la primera escritura; no hace falta crearlas a mano.

`usuarios/{uid}` guarda nombres, apellidos, teléfono, zona, departamento,
preferencias de búsqueda, correo, aceptación de términos y estado de
suspensión. La persona titular y el SuperUsuario autorizado pueden consultar
ese perfil. `datosPrivados/{uid}` guarda CI, fecha de nacimiento y dirección;
solo la cuenta titular puede leerlos. Estos datos no se incluyen en anuncios
públicos. Las coordenadas publicadas con un anuncio se redondean para
representar una zona aproximada. Las cuentas anteriores
sin perfil reciben `legacyProfile: true` y no vuelven a aceptar términos al
iniciar sesión.
`configuracion/terminos` contiene el texto y la versión pública; solo el
SuperUsuario puede editarla. Cambiar los términos no bloquea el acceso de las
cuentas ya creadas.
`reportes/{anuncioId}_{uid}` registra un reporte por Usuario y anuncio,
incluyendo una captura JPEG en `evidencia` (hasta 450 KiB).
`solicitudesCompra/{anuncioId}_{uid}` guarda la solicitud privada del comprador
al vendedor y el precio de la versión solicitada. Aceptar reserva el anuncio
y marcarlo como vendido cierra la solicitud. Cada transición actualiza ambos
documentos en una transacción.

`conversaciones/{anuncioId}_{compradorUid}` registra a los dos participantes.
Los mensajes están en su subcolección `mensajes`; cada mensaje identifica al
emisor y solo los participantes pueden leerlo o enviarlo.
`solicitudesRecuperacion/{ticket}` guarda el correo, el estado y las fechas.
La persona puede leer una solicitud únicamente con su ticket; solo el
SuperUsuario puede listar solicitudes y aprobarlas o rechazarlas.

El catálogo y los paneles también leen los documentos previos. Un anuncio
antiguo puede llevar `precio` en bolivianos enteros, `estadoEquipo` y
`ubicacion`. Al editarlo se guarda `precioCentavos` y `condicion` y se conserva
su ubicación. Las solicitudes y reportes anteriores pueden referirse al
anuncio con `listingId`. Sus documentos mantienen el mismo ID.

Para documentos de esquemas anteriores en `anuncios`, migra sus registros
y comprobantes con acceso administrativo. Conserva el ID y el UID del
vendedor, mapea `pendiente` a `pending` y `publicado` a `approved`,
y convierte los bytes de `imagenURL` a una URL de datos. Los comprobantes
privados anteriores de texto siguen visibles para el SuperUsuario. Si la
cuenta vendedora anterior era anónima, el registro desde esa sesión vincula
las credenciales conservando el UID.
