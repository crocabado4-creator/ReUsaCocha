import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:reusa_cocha/main.dart';
import 'package:reusa_cocha/listing_photo.dart';
import 'package:reusa_cocha/submission_page.dart';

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

  testWidgets('El formulario admite Tab y activación con Enter', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SubmissionPage(
          onSubmit: (_, _, _, _) async => fail('Formulario incompleto'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tab() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }

    bool isFocused(int position) => tester
        .widget<EditableText>(find.byType(EditableText).at(position))
        .focusNode
        .hasFocus;

    await tab();
    expect(isFocused(0), isTrue);
    await tab();
    expect(isFocused(1), isTrue);
    await tab();
    expect(isFocused(2), isTrue);
    await tab(); // Elegir foto.
    await tab(); // Enviar a revisión.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Completa este campo.'), findsNWidgets(3));
  });
}
