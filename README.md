# ReUsa Cocha

Android y Flutter Web comparten Firebase Authentication y la colección
`listings` de Cloud Firestore en el proyecto `reusa-cocha`. La aplicación usa
Firestore como único almacenamiento y funciona con el plan Spark.

Ejecuta `flutter run` con un dispositivo Android o `flutter run -d chrome`
para abrir la app en Chrome. Para compilar Android, usa JDK 21 con el
Gradle 8.14 del proyecto. La cuenta autenticada se conserva si existe.
Para los visitantes que envían anuncios, habilita el acceso anónimo en
Firebase Authentication. Publica [firestore.rules](firestore.rules) antes de
usar el flujo de envío con el proyecto remoto.

## Revisar la propiedad de un equipo

1. La app guarda el anuncio en `listings/{id}` con estado `pending` y su
   comprobante en `revisionesPropiedad/{id}`, en una sola operación.
2. El vendedor puede consultar su comprobante por ID. Los moderadores con
   el atributo personalizado `moderator: true` pueden consultar los
   comprobantes y aprobar anuncios. También se puede revisar desde la
   consola de Firebase con acceso administrativo.
3. Tras verificar el comprobante, cambia `estado` a `approved`. El catálogo
   público consulta únicamente anuncios con ese estado.

La foto se comprime a JPEG de hasta 150 KiB antes de codificarla y se
guarda en `imagenURL` como `data:image/jpeg;base64,...`.

Si hay documentos del esquema anterior en `anuncios`, migra sus registros
y comprobantes con acceso administrativo antes de publicar el nuevo catálogo.
Conserva el ID y el UID del vendedor, pasa de `pendiente` a `pending` y de
`publicado` a `approved`, y convierte los bytes de `imagenURL` a una URL de
datos con el nuevo límite. Añade `propietarioUid` al comprobante privado
usando el UID del anuncio asociado.
