import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'listing_photo.dart';
import 'data/listing_repository.dart';

class SubmissionPage extends StatefulWidget {
  const SubmissionPage({
    super.key,
    required this.repository,
    this.listingId,
    this.listing = const {},
    this.evidence = const {},
  });

  final ListingRepository repository;
  final String? listingId;
  final Map<String, dynamic> listing;
  final Map<String, dynamic> evidence;

  @override
  State<SubmissionPage> createState() => _SubmissionPageState();
}

class _SubmissionPageState extends State<SubmissionPage> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _proof = TextEditingController();
  final _price = TextEditingController();
  final _serial = TextEditingController();
  final _imei = TextEditingController();
  final _picker = ImagePicker();
  Uint8List? _photo;
  Uint8List? _proofPhoto;
  bool _busy = false;
  String? _error;
  String _category = 'Celulares';
  String _condition = 'Bueno';
  String _location = 'Centro';

  @override
  void initState() {
    super.initState();
    final ad = widget.listing;
    final proof = widget.evidence;
    _title.text = ad['titulo'] as String? ?? '';
    _description.text = ad['descripcion'] as String? ?? '';
    _price.text = ad['precio']?.toString() ?? '';
    _category = ad['categoria'] as String? ?? _category;
    _condition = ad['estadoEquipo'] as String? ?? _condition;
    _location = ad['ubicacion'] as String? ?? _location;
    _photo = decodeListingPhoto(ad['imagenURL']);
    _proof.text = proof['comprobante'] as String? ?? '';
    _proofPhoto = decodeListingPhoto(proof['fotoComprobante']);
    _serial.text = proof['serial'] as String? ?? '';
    _imei.text = proof['imei'] as String? ?? '';
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _proof.dispose();
    _price.dispose();
    _serial.dispose();
    _imei.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto({bool proof = false}) async {
    if (_busy) return;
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
      if (mounted) {
        setState(() {
          if (proof) {
            _proofPhoto = jpeg;
          } else {
            _photo = jpeg;
          }
        });
      }
    } on Exception {
      if (mounted) setState(() => _error = 'No se pudo preparar la foto.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final photo = _photo;
    if (photo == null) {
      setState(() => _error = 'Elige una foto del equipo.');
      return;
    }
    if (_proof.text.trim().isEmpty && _proofPhoto == null) {
      setState(
        () => _error = 'Agrega una descripción o una foto del comprobante.',
      );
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
      await widget.repository.submit(
        listingId: widget.listingId,
        title: title,
        description: description,
        proof: proof,
        proofPhoto: _proofPhoto == null
            ? null
            : encodeListingPhoto(_proofPhoto!),
        serial: _serial.text.trim(),
        imei: _imei.text.trim(),
        photo: encodeListingPhoto(photo),
        category: _category,
        price: int.parse(_price.text.trim()),
        condition: _condition,
        location: _location,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Anuncio enviado a revisión de propiedad.'),
        ),
      );
      if (widget.listingId != null) {
        Navigator.of(context).pop();
      } else {
        _form.currentState!.reset();
        _title.clear();
        _description.clear();
        _proof.clear();
        _price.clear();
        _serial.clear();
        _imei.clear();
        setState(() {
          _photo = null;
          _proofPhoto = null;
        });
      }
    } on Exception {
      if (mounted) {
        setState(
          () => _error =
              'No se pudo enviar el anuncio. Revisa tu sesión e intenta de nuevo.',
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
    bool required = true,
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
      validator: (value) => required && (value == null || value.trim().isEmpty)
          ? 'Completa este campo.'
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.listingId == null ? 'Nuevo anuncio' : 'Corregir anuncio',
        ),
      ),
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
                  _field(_title, 'Título o marca y modelo', 100),
                  DropdownButtonFormField<String>(
                    initialValue: _category,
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
                            (int.parse(v!.trim()) <= 0 ||
                                int.parse(v.trim()) > 9007199254740991)
                        ? 'Ingresa un precio mayor a cero.'
                        : null,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: _condition,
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
                    required: false,
                  ),
                  if (_proofPhoto case final evidence?)
                    Image.memory(evidence, height: 140, fit: BoxFit.contain),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _pickPhoto(proof: true),
                    child: Text(
                      _proofPhoto == null
                          ? 'Adjuntar foto del comprobante'
                          : 'Cambiar foto del comprobante',
                    ),
                  ),
                  _field(
                    _serial,
                    'Número de serie (privado, si se solicita)',
                    100,
                    required: false,
                  ),
                  _field(
                    _imei,
                    'IMEI (privado, si se solicita)',
                    30,
                    required: false,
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
                    child: Text(
                      widget.listingId == null
                          ? 'Enviar a revisión'
                          : 'Reenviar a revisión',
                    ),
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
