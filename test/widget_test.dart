import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:latlong2/latlong.dart';
import 'package:reusa_cocha/main.dart';
import 'package:reusa_cocha/listing.dart';
import 'package:reusa_cocha/listing_account.dart';
import 'package:reusa_cocha/listing_photo.dart';
import 'package:reusa_cocha/marketplace_map.dart';
import 'package:reusa_cocha/recovery_page.dart';
import 'package:reusa_cocha/submission_page.dart';
import 'package:reusa_cocha/superuser_page.dart';

void main() {
  testWidgets('Muestra el inicio sin equipos publicados', (tester) async {
    await tester.pumpWidget(
      MyApp(
        publishedAds: Stream.value([]),
        submissionPage: (_) => const SizedBox(),
      ),
    );
    await tester.pump();

    expect(find.text('ReUsa Cocha'), findsOneWidget);
    expect(find.text('Aún no hay equipos publicados'), findsOneWidget);
  });

  testWidgets('Muestra la foto JPEG de Firestore desde memoria', (
    tester,
  ) async {
    final jpeg = compressPhoto(
      image.encodePng(image.Image(width: 16, height: 16)),
    );
    await tester.pumpWidget(
      MyApp(
        publishedAds: Stream.value([
          {
            'titulo': 'Taladro',
            'descripcion': 'En buen estado',
            'imagenURL': encodeListingPhoto(jpeg),
          },
        ]),
        submissionPage: (_) => const SizedBox(),
      ),
    );
    await tester.pump();

    expect(find.text('Taladro'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is MemoryImage,
      ),
      findsOneWidget,
    );
    expect(image.decodeJpg(jpeg), isNotNull);
    expect(jpeg.length, lessThanOrEqualTo(maxPhotoBytes));
  });

  test('Rechaza imágenes mayores a 150 KiB antes de codificar', () {
    expect(
      () => encodeListingPhoto(Uint8List(maxPhotoBytes + 1)),
      throwsFormatException,
    );
  });

  testWidgets('La cuadrícula adapta las columnas al ancho', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MyApp(
        publishedAds: Stream.value([
          {'titulo': 'Taladro'},
        ]),
        submissionPage: (_) => const SizedBox(),
      ),
    );
    await tester.pump();
    int columns() {
      final grid = tester.widget<SliverGrid>(find.byType(SliverGrid));
      return (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount;
    }

    expect(columns(), 1);
    await tester.binding.setSurfaceSize(const Size(1100, 700));
    await tester.pump();
    expect(columns(), 3);
  });

  testWidgets('Busca, filtra por precio y abre la ficha del equipo', (
    tester,
  ) async {
    await tester.pumpWidget(
      MyApp(
        publishedAds: Stream.value([
          {
            'id': 'celular',
            'propietarioUid': 'vendedor',
            'titulo': 'Celular',
            'categoria': 'Electrónica',
            'precioCentavos': 20000,
          },
          {
            'id': 'taladro',
            'titulo': 'Taladro',
            'categoria': 'Herramientas',
            'precioCentavos': 10000,
          },
        ]),
        submissionPage: (_) => const SizedBox(),
        reportPage: (_, listing) =>
            Scaffold(body: Text('Reporte de ${listing.id}')),
        purchasePage: (_, listing) =>
            Scaffold(body: Text('Compra de ${listing.id}')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'electronica');
    await tester.pumpAndSettle();
    expect(find.text('Celular'), findsOneWidget);
    expect(find.text('Taladro'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('Filtros'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Precio mínimo (Bs)'),
      '150',
    );
    await tester.tap(find.text('Aplicar'));
    await tester.pumpAndSettle();
    expect(find.text('Taladro'), findsNothing);
    await tester.ensureVisible(find.text('Celular'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Celular'));
    await tester.pumpAndSettle();
    expect(find.text('Categoría · Electrónica'), findsOneWidget);
    expect(find.text('Solicitar compra'), findsOneWidget);
    await tester.tap(find.text('Reportar anuncio'));
    await tester.pumpAndSettle();
    expect(find.text('Reporte de celular'), findsOneWidget);
  });

  testWidgets('El formulario admite Tab y valida un envío incompleto', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: SubmissionPage(
          onSubmit: (_) async => fail('Formulario incompleto'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).first)
          .focusNode
          .hasFocus,
      isTrue,
    );
    await tester.tap(find.text('Enviar a revisión'));
    await tester.pumpAndSettle();
    expect(find.text('Completa este campo.'), findsNWidgets(4));
    expect(find.text('Selecciona una opción.'), findsNWidgets(2));
  });

  test('Convierte el precio sin redondeo y valida los límites', () {
    expect(parsePrice('12,05'), 1205);
    expect(parsePrice('12.5'), 1250);
    expect(parsePrice('0,01'), 1);
    expect(parsePrice('9999999,99'), 999999999);
    expect(parsePrice('0'), isNull);
    expect(parsePrice('1,005'), isNull);
    expect(parsePrice('10000000'), isNull);
  });

  test(
    'Un anuncio antiguo con campos incompatibles conserva los datos legibles',
    () {
      final listing = Listing('antiguo', {
        'titulo': 'Equipo usado',
        'estado': 'approved',
        'precioCentavos': '12000',
        'imagenURL': [255, 216],
        'creadoEn': '2024-02-01',
      });

      expect(listing.title, 'Equipo usado');
      expect(listing.status, ListingStatus.approved);
      expect(listing.priceInCents, isNull);
      expect(listing.createdAt, isNull);
      expect(listing.imageUrl, isNull);
    },
  );

  test('Lee precio en bolivianos, estado y zona del esquema previo', () {
    final listing = Listing('anuncio-previo', {
      'estado': 'approved',
      'precio': 950,
      'estadoEquipo': 'Como nuevo',
      'ubicacion': 'Cala Cala',
    });

    expect(listing.priceInCents, 95000);
    expect(listing.condition, 'Como nuevo');
    expect(listing.location, 'Cala Cala');
  });

  testWidgets('Filtra por departamento y muestra insignia Vendido en Inicio', (
    tester,
  ) async {
    await tester.pumpWidget(
      MyApp(
        publishedAds: Stream.value([
          {
            'id': 'cbba-1',
            'titulo': 'Laptop Cochabamba',
            'departamento': 'Cochabamba',
            'estado': 'sold',
            'precioCentavos': 150000,
          },
          {
            'id': 'lpz-1',
            'titulo': 'Monitor La Paz',
            'departamento': 'La Paz',
            'estado': 'approved',
            'precioCentavos': 80000,
          },
        ]),
        submissionPage: (_) => const SizedBox(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Laptop Cochabamba'), findsOneWidget);
    expect(find.text('Vendido'), findsOneWidget);
    expect(find.text('Monitor La Paz'), findsNothing);
  });

  testWidgets(
    'Muestra el formulario de verificación de identidad con los 4 campos requeridos',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: RecoveryPage(previewVerificationForm: true)),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextField, 'Nombre'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Apellido'), findsOneWidget);
      expect(find.text('Nombre completo (nombres y apellidos)'), findsNothing);
      expect(
        find.widgetWithText(TextField, 'Carnet de identidad (CI)'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextField, 'Número de celular'),
        findsOneWidget,
      );
      expect(find.text('Seleccionar fecha de nacimiento'), findsOneWidget);
      expect(find.text('Verificar'), findsOneWidget);
      expect(find.text('Nueva contraseña'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'Nombre'),
        'Carlos',
      );
      await tester.ensureVisible(find.text('Verificar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verificar'));
      await tester.pump();
      expect(
        find.textContaining(
          'nombre, apellido, CI, número de celular y fecha de nacimiento',
        ),
        findsOneWidget,
      );
    },
  );

  test('Calcula etiquetas de cercanía y genera ticket determinístico de 20 chars', () {
    final kmNear = calculateDistanceKm(
      cochabambaCenter,
      const LatLng(-17.39, -66.15),
    );
    expect(proximityTag(kmNear), 'Muy cerca');
    expect(proximityTag(65), 'Lejos');
    final ticket = recoveryTicketId('Usuario@Ejemplo.com');
    expect(ticket.length, 20);
    expect(ticket, recoveryTicketId('usuario@ejemplo.com'));
  });

  testWidgets(
    'SuperUsuario en Inicio solo muestra funciones administrativas en móvil y web',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MyApp(
          superUserOverride: true,
          publishedAds: Stream.value([
            {
              'id': 'celular-admin',
              'propietarioUid': 'vendedor-1',
              'titulo': 'Celular',
              'categoria': 'Electrónica',
              'precioCentavos': 20000,
              'departamento': 'Cochabamba',
            },
          ]),
          submissionPage: (_) => const SizedBox(),
          accountPage: (_) => const SizedBox(),
          profilePage: (_) => const SizedBox(),
          messagePage: (_, _) => const SizedBox(),
          purchasePage: (_, _) => const SizedBox(),
          reportPage: (_, _) => const SizedBox(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Centro de Control · SuperAdmin'), findsOneWidget);
      expect(find.text('ReUsa Cocha · SuperAdmin'), findsOneWidget);
      expect(find.text('Notificaciones'), findsOneWidget);
      expect(find.text('Anuncios'), findsOneWidget);
      expect(find.text('Reportes'), findsOneWidget);
      expect(find.text('Usuarios'), findsOneWidget);
      expect(find.text('Recuperación'), findsOneWidget);
      expect(find.text('Términos'), findsOneWidget);
      expect(find.text('Cerrar sesión'), findsOneWidget);
      expect(find.text('Publicar'), findsNothing);
      expect(find.text('Mis anuncios'), findsNothing);
      expect(find.byTooltip('Mi perfil y ubicación'), findsNothing);
      expect(find.byTooltip('Iniciar sesión / Mi perfil'), findsNothing);
      expect(find.text('Celular'), findsNothing);

      await tester.tap(find.text('Recuperación'));
      await tester.pumpAndSettle();
      expect(find.text('Cargando datos'), findsNothing);
      expect(find.text('No hay solicitudes en este filtro'), findsOneWidget);

      await tester.binding.setSurfaceSize(const Size(360, 700));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Términos y condiciones'), findsOneWidget);
      expect(find.byTooltip('Cerrar sesión'), findsOneWidget);
      expect(find.text('Centro de Control · SuperAdmin'), findsOneWidget);
      expect(find.text('Publicar'), findsNothing);
      expect(find.text('Mis anuncios'), findsNothing);
    },
  );

  testWidgets(
    'Nueva contraseña de recuperación no pide código oobCode',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: NewPasswordRecoveryPage(email: 'usuario@ejemplo.com'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(TextFormField, 'Nueva contraseña'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextFormField, 'Confirmar nueva contraseña'),
        findsOneWidget,
      );
      expect(find.text('Guardar contraseña'), findsOneWidget);
      expect(find.textContaining('oobCode'), findsNothing);
    },
  );

  testWidgets(
    'SuperAdmin puede sugerir correcciones y rechazar según términos sin bloquear botones',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final sample = Listing('ad-1', {
        'titulo': 'Laptop HP',
        'descripcion': 'Core i5',
        'estado': 'pending',
        'propietarioUid': 'seller-1',
      });
      ({String status, String reason})? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () async {
                    result = await showListingReviewDialogForTest(
                      context,
                      listing: sample,
                    );
                  },
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Sugerir correcciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sugerir correcciones'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, '¿Qué debe corregir en la publicación?'),
        'Mejora la foto del comprobante.',
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Enviar correcciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar correcciones'));
      await tester.pumpAndSettle();
      expect(result?.status, ListingStatus.correctionsRequested.name);
      expect(result?.reason, 'Mejora la foto del comprobante.');

      result = null;
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Rechazar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rechazar'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('2. Artículos y conductas prohibidas'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('2. Artículos y conductas prohibidas'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Confirmar rechazo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar rechazo'));
      await tester.pumpAndSettle();
      expect(result?.status, ListingStatus.rejected.name);
      expect(result?.reason, contains('Según Términos y condiciones'));
      expect(result?.reason, contains('2. Artículos y conductas prohibidas'));
    },
  );

  testWidgets('Pantalla de notificaciones de usuario renderiza filtros y estado vacío', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: UserNotificationsPage(uid: 'u1')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notificaciones'), findsOneWidget);
    expect(find.text('Por corregir'), findsOneWidget);
    expect(find.text('Rechazadas / Anuladas'), findsOneWidget);
    expect(find.text('Aprobadas'), findsOneWidget);
    expect(find.text('No tienes notificaciones'), findsOneWidget);
  });
}
