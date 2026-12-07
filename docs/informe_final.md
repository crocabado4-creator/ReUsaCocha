# ReUsa Cocha — informe del sprint

**Objetivo.** Facilitar la compra y venta de equipos electrónicos usados en Cochabamba, mostrando solo los anuncios cuya evidencia de propiedad fue revisada.

**Integrantes.** Rocabado Medrano Carlos Alejandro; Brian Luis Aranibar Condori.

## Funciones entregadas

Registro e inicio/cierre de sesión con Firebase Authentication; publicación autenticada con datos del equipo, foto y comprobante privado; aprobación por un moderador; catálogo de aprobados con búsqueda y filtros por categoría y precio; ficha con solicitud de compra y reporte; aceptación/rechazo de solicitudes; estado vendido; mapa OpenStreetMap con atribución. Firestore sincroniza los datos; el catálogo se conserva localmente con SQLite en Android y almacenamiento del navegador en Web. Las fotos se envían a Cloudinary si está configurado el preset de carga; sin él, la demo usa JPEG comprimido en Firestore.

## Datos y responsabilidades

Firestore guarda anuncios en `listings`, comprobantes privados en `revisionesPropiedad`, solicitudes en `solicitudesCompra` y reportes en `reportes`. El comprobante solo se consulta por el vendedor o un moderador. El catálogo filtra por estado `approved`; una solicitud empieza en `pending`, y el vendedor puede cambiarla a `accepted` o `rejected`.

| Integrante | Responsabilidad | Tarjeta Trello | Commit / PR | Resultado verificable |
|---|---|---|---|---|
| Rocabado Medrano Carlos Alejandro | Configuración, datos, autenticación y publicación/revisión | Completar con URL de tarjeta | Completar con URL | Formulario de publicación y cola moderadora |
| Brian Luis Aranibar Condori | Catálogo, filtros, ficha, solicitudes y reportes | Completar con URL de tarjeta | Completar con URL | Búsqueda, ficha y registro de compra/reporte |

## Pruebas funcionales

Completar la última columna después de ejecutar cada prueba en el dispositivo de demostración.

| Caso | Procedimiento | Resultado esperado | Resultado obtenido |
|---|---|---|---|
| Publicar y aprobar | Enviar un anuncio como vendedor; abrirlo con moderador; revisar comprobante y aprobar. | No aparece antes de aprobar; aparece después. | Pendiente de ejecución. |
| Buscar y filtrar | Buscar por texto y cambiar categoría y rango de precio. | Solo aparecen coincidencias. | Pendiente de ejecución. |
| Solicitar y reportar | Enviar solicitud como comprador; decidirla como vendedor; enviar reporte. | Estados se guardan en Firestore y el anuncio queda disponible para moderación. | Pendiente de ejecución. |

**Demostración/video:** añadir enlace. **Repositorio:** https://github.com/crocabado4-creator/ReUsaCocha/tree/Aranibar. **Trello:** añadir enlace de acceso al tablero.
