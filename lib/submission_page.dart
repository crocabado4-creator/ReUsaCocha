import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'listing_photo.dart';

class SubmissionPage extends StatefulWidget {
  const SubmissionPage({super.key, required this.onSubmit});

  final Future<void> Function(
    String title,
    String description,
    String proof,
    String photo,
  )
  onSubmit;

  @override
  State<SubmissionPage> createState() => _SubmissionPageState();
}

class _SubmissionPageState extends State<SubmissionPage> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _proof = TextEditingController();
  final _picker = ImagePicker();
  Uint8List? _photo;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _proof.dispose();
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
      await widget.onSubmit(
        title,
        description,
        proof,
        encodeListingPhoto(photo),
      );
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
                  _field(
                    _description,
                    'Descripción pública',
                    1000,
                    maxLines: 3,
                  ),
                  _field(
                    _proof,
                    'Referencia del comprobante de propiedad (privada)',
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
