import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'listing_photo.dart';
import 'services/cloudinary_service.dart';

class SubmissionPage extends StatefulWidget {
  const SubmissionPage({
    super.key,
    required this.onSubmit,
    this.onSubmitDetails,
  });

  final Future<void> Function(
    String title,
    String description,
    String proof,
    String photo,
  )
  onSubmit;
  final Future<void> Function({
    required String title,
    required String description,
    required String proof,
    required String photo,
    required String category,
    required int price,
    required String condition,
    required String location,
  })?
  onSubmitDetails;

  @override
  State<SubmissionPage> createState() => _SubmissionPageState();
}

class _SubmissionPageState extends State<SubmissionPage> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _proof = TextEditingController();
  final _price = TextEditingController();
  final _picker = ImagePicker();
  Uint8List? _photo;
  bool _busy = false;
  String? _error;
  String _category = 'Celulares';
  String _condition = 'Bueno';
  String _location = 'Centro';

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _proof.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        requestFullMetadata: false,
      );
      if (file == null || !mounted) return;
      final jpeg = await compute(compressPhoto, await file.readAsBytes());
      if (mounted) setState(() => _photo = jpeg);
    } on Exception {
      if (mounted) setState(() => _error = 'No se pudo preparar la foto.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final photo = _photo;
    if (photo == null) {
      setState(() => _error = 'Elige una foto del equipo.');
      return;
    }
    final title = _title.text.trim();
    final description = _description.text.trim();
    final proof = _proof.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final imageUrl = await CloudinaryService().uploadImage(photo);
      if (widget.onSubmitDetails case final submit?) {
        await submit(
          title: title,
          description: description,
          proof: proof,
          photo: imageUrl,
          category: _category,
          price: int.parse(_price.text.trim()),
          condition: _condition,
          location: _location,
        );
      } else {
        await widget.onSubmit(
          title,
          description,
          proof,
          encodeListingPhoto(photo),
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Anuncio enviado a revisión de propiedad.'),
        ),
      );
      Navigator.of(context).pop();
    } on FirebaseException {
      if (mounted) {
        setState(
          () => _error = 'No se pudo enviar el anuncio. Intenta de nuevo.',
        );
      }
    } on Exception catch (error) {
      if (mounted)
        setState(() => _error = 'No se pudo completar la publicación: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(
    TextEditingController controller,
    String label,
    int maxLength, {
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !_busy,
      decoration: InputDecoration(labelText: label),
      textInputAction: maxLines == 1
          ? TextInputAction.next
          : TextInputAction.newline,
      maxLength: maxLength,
      maxLines: maxLines,
      validator: (value) =>
          value == null || value.trim().isEmpty ? 'Completa este campo.' : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo anuncio')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: FocusTraversalGroup(
            policy: ReadingOrderTraversalPolicy(),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _field(_title, 'Nombre del equipo', 100),
                  DropdownButtonFormField<String>(
                    value: _category,
                    decoration: const InputDecoration(labelText: 'Categoría'),
                    items:
                        const [
                              'Celulares',
                              'Computadoras',
                              'Tablets',
                              'Audio',
                              'Otros',
                            ]
                            .map(
                              (v) => DropdownMenuItem(value: v, child: Text(v)),
                            )
                            .toList(),
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => _category = v!),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: _location,
                    decoration: const InputDecoration(
                      labelText: 'Zona aproximada del equipo',
                      helperText:
                          'Se muestra un punto de referencia, no tu dirección exacta.',
                    ),
                    items: const ['Centro', 'Cala Cala', 'Tiquipaya']
                        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                        .toList(),
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => _location = v!),
                  ),
                  TextFormField(
                    controller: _price,
                    enabled: !_busy,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Precio (Bs)'),
                    validator: (v) =>
                        int.tryParse(v?.trim() ?? '') == null ||
                            int.parse(v!.trim()) <= 0
                        ? 'Ingresa un precio mayor a cero.'
                        : null,
                  ),
                  DropdownButtonFormField<String>(
                    value: _condition,
                    decoration: const InputDecoration(
                      labelText: 'Estado del equipo',
                    ),
                    items: const ['Como nuevo', 'Bueno', 'Regular']
                        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                        .toList(),
                    onChanged: _busy
                        ? null
                        : (v) => setState(() => _condition = v!),
                  ),
                  _field(
                    _description,
                    'Descripción pública',
                    1000,
                    maxLines: 3,
                  ),
                  _field(
                    _proof,
                    'Comprobante de propiedad (privado, no incluyas datos de pago)',
                    1000,
                    maxLines: 3,
                  ),
                  if (photo != null)
                    Image.memory(photo, height: 200, fit: BoxFit.contain),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _pickPhoto,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(photo == null ? 'Elegir foto' : 'Cambiar foto'),
                  ),
                  if (_error case final error?)
                    Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  if (_busy) const LinearProgressIndicator(),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: const Text('Enviar a revisión'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
