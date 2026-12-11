import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'listing.dart';
import 'listing_photo.dart';
import 'marketplace_map.dart';

class SubmissionPage extends StatefulWidget {
  const SubmissionPage({
    super.key,
    required this.onSubmit,
    this.listing = const {},
    this.proof = const {},
  });

  final Future<void> Function(ListingDraft) onSubmit;
  final Map<String, dynamic> listing;
  final Map<String, dynamic> proof;

  @override
  State<SubmissionPage> createState() => _SubmissionPageState();
}

class _SubmissionPageState extends State<SubmissionPage> {
  final _form = GlobalKey<FormState>();
  late final _existing = Listing('', widget.listing);
  late final _zone = TextEditingController(text: _existing.location ?? '');
  late final _fields = {
    for (final key in ['titulo', 'marca', 'modelo', 'descripcion'])
      key: TextEditingController(text: _text(widget.listing[key])),
    'precio': TextEditingController(text: _initialPrice()),
    for (final key in ['serial', 'imei'])
      key: TextEditingController(text: _text(widget.proof[key])),
  };
  late String? _category = _existing.category;
  late String? _condition = _existing.condition;
  late String? _department = _existing.department ?? 'Cochabamba';
  late double? _latitude = _existing.latitude;
  late double? _longitude = _existing.longitude;
  late Uint8List? _photo = decodeListingPhoto(widget.listing['imagenURL']);
  late Uint8List? _proof = decodeListingPhoto(
    widget.proof['comprobante'],
    limit: maxProofBytes,
  );
  bool _declared = false;
  bool _busy = false;
  String? _error;
  bool _saving = false;

  String? _text(Object? value) => value is String ? value : null;

  String? _initialPrice() {
    final price = _existing.priceInCents;
    return price == null ? null : formatPrice(price);
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    _zone.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool proof}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      );
      if (file == null || !mounted) return;
      if (await file.length() > 20 * 1024 * 1024) {
        throw const FormatException('El archivo original supera 20 MiB.');
      }
      final jpeg = await compute(
        proof ? compressProof : compressPhoto,
        await file.readAsBytes(),
      );
      if (mounted) {
        setState(() {
          if (proof) {
            _proof = jpeg;
          } else {
            _photo = jpeg;
          }
        });
      }
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Exception {
      if (mounted) setState(() => _error = 'No se pudo abrir la imagen.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _value(String key) => _fields[key]!.text.trim();

  Future<void> _chooseLocation() async {
    final location = await Navigator.of(context).push<MapLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          initialLatitude: _latitude,
          initialLongitude: _longitude,
          initialZone: _zone.text,
        ),
      ),
    );
    if (location == null || !mounted) return;
    setState(() {
      _latitude = location.latitude;
      _longitude = location.longitude;
      _zone.text = location.zone;
    });
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final photo = _photo;
    final proof = _proof;
    if (photo == null || proof == null || !_declared ||
        _latitude == null || _longitude == null || _zone.text.trim().isEmpty ||
        _department == null) {
      setState(
        () => _error = 'Completa la ubicación, adjunta ambas imágenes y confirma la declaración.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSubmit(
        ListingDraft(
          publicFields: {
            for (final key in ['titulo', 'marca', 'modelo', 'descripcion'])
              key: _value(key),
            'categoria': _category!,
            'condicion': _condition!,
            'departamento': _department!,
            'ubicacion': _zone.text.trim(),
            'latitud': double.parse(_latitude!.toStringAsFixed(2)),
            'longitud': double.parse(_longitude!.toStringAsFixed(2)),
            'precioCentavos': parsePrice(_value('precio'))!,
            'imagenURL': encodeListingPhoto(photo),
          },
          privateFields: {
            'comprobante': encodeProofPhoto(proof),
            'declaracionPropiedad': true,
            'serial': _value('serial'),
            'imei': _value('imei'),
          },
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Anuncio enviado a revisión de propiedad.'),
        ),
      );
      Navigator.of(context).pop();
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(
          () => _error = error.code == 'permission-denied'
              ? 'El anuncio cambió de estado o la cuenta no tiene permiso.'
              : 'No se pudo confirmar el guardado. Revisa la conexión.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _saving = false;
        });
      }
    }
  }

  Widget _field(String key, String label, int limit, {int lines = 1}) =>
      TextFormField(
        controller: _fields[key],
        enabled: !_busy,
        decoration: InputDecoration(labelText: label),
        maxLength: limit,
        maxLines: lines,
        keyboardType: key == 'precio'
            ? const TextInputType.numberWithOptions(decimal: true)
            : key == 'imei'
            ? TextInputType.number
            : null,
        validator: (_) {
          final value = _value(key);
          if (key == 'precio') {
            return parsePrice(value) == null
                ? 'Introduce un precio válido.'
                : null;
          }
          if (key == 'imei') {
            return value.isEmpty || RegExp(r'^\d{15}$').hasMatch(value)
                ? null
                : 'El IMEI debe tener 15 dígitos.';
          }
          if (key == 'serial') return null;
          return value.isEmpty ? 'Completa este campo.' : null;
        },
      );

  Widget _choice(
    String label,
    List<String> values,
    String? selected,
    ValueChanged<String?> changed,
  ) => DropdownButtonFormField<String>(
    initialValue: values.contains(selected) ? selected : null,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final value in values)
        DropdownMenuItem(value: value, child: Text(value)),
    ],
    onChanged: _busy ? null : (value) => setState(() => changed(value)),
    validator: (value) => value == null ? 'Selecciona una opción.' : null,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.listing.isEmpty ? 'Nuevo anuncio' : 'Editar anuncio'),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.listing['motivoRevision'] case final String reason)
                Text('Motivo de la revisión · $reason'),
              _field('titulo', 'Nombre del equipo', 100),
              _choice(
                'Categoría',
                categories,
                _category,
                (value) => _category = value,
              ),
              _field('marca', 'Marca', 80),
              _field('modelo', 'Modelo', 80),
              _field('descripcion', 'Descripción pública', 1000, lines: 3),
              _choice(
                'Condición',
                conditions,
                _condition,
                (value) => _condition = value,
              ),
              _choice(
                'Departamento',
                bolivianDepartments,
                _department,
                (value) => _department = value,
              ),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.map_outlined),
                  title: Text(_zone.text.trim().isEmpty ? 'Ubicación aproximada' : _zone.text),
                  subtitle: Text(_latitude == null
                      ? 'Marca una zona en el mapa; no marques tu domicilio exacto.'
                      : 'Ubicación aproximada guardada'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy ? null : _chooseLocation,
                ),
              ),
              _field('precio', 'Precio (Bs)', 10),
              if (_photo case final photo?) Image.memory(photo, height: 200),
              OutlinedButton(
                onPressed: _busy ? null : () => _pick(proof: false),
                child: const Text('Elegir foto del equipo'),
              ),
              if (_proof case final proof?) Image.memory(proof, height: 200),
              OutlinedButton(
                onPressed: _busy ? null : () => _pick(proof: true),
                child: const Text('Elegir foto del comprobante privado'),
              ),
              const Text(
                'Adjunta una factura, recibo o comprobante de transferencia que permita identificar este equipo.',
              ),
              _field('serial', 'Número de serie privado (opcional)', 100),
              _field('imei', 'IMEI privado (opcional)', 15),
              CheckboxListTile(
                value: _declared,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _declared = value!),
                title: const Text('Declaro que el equipo es de mi propiedad.'),
              ),
              if (_error case final error?)
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (_busy) const LinearProgressIndicator(),
              if (_saving)
                const Text('Guardando. Si tarda, revisa la conexión.'),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(
                  widget.listing.isEmpty
                      ? 'Enviar a revisión'
                      : 'Reenviar a revisión',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
