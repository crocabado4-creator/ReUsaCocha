import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:reusa_cocha/main.dart';
import 'package:reusa_cocha/data/listing_repository.dart';
import 'package:reusa_cocha/submission_page.dart';
import 'package:reusa_cocha/listing_photo.dart';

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
    expect(tester.widget<Image>(find.byType(Image)).image, isA<MemoryImage>());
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
      final grid = tester.widget<GridView>(find.byType(GridView));
      return (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount;
    }

    expect(columns(), 1);
    await tester.binding.setSurfaceSize(const Size(1100, 700));
    await tester.pump();
    expect(columns(), 3);
  });
  testWidgets('El formulario admite Tab y valida los campos al enviar', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(home: SubmissionPage(repository: _UnusedRepository())),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).first)
          .focusNode
          .hasFocus,
      isTrue,
    );
    final button = find.widgetWithText(FilledButton, 'Enviar a revisión');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Completa este campo.'), findsNWidgets(2));
    expect(find.text('Ingresa un precio mayor a cero.'), findsOneWidget);
  });
}

class _UnusedRepository implements ListingRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      fail('No se debe escribir desde un formulario inválido.');
}
