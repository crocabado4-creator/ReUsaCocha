import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'firebase_connection.dart';
import 'listing.dart';
import 'listing_photo.dart';
import 'marketplace_theme.dart';

const _reasons = [
  'Artículo prohibido o robado',
  'Fraude o estafa',
  'Contenido inapropiado',
  'Información engañosa',
  'Acoso o conducta indebida',
  'Otro',
];

class ListingReportPage extends StatefulWidget {
  const ListingReportPage({
    super.key,
    required this.uid,
    required this.listing,
    this.conversationId,
    this.reportedUid,
  });

  final String uid;
  final Listing listing;
  final String? conversationId;
  final String? reportedUid;

  @override
  State<ListingReportPage> createState() => _ListingReportPageState();
}

class _ListingReportPageState extends State<ListingReportPage> {
  final _form = GlobalKey<FormState>();
  String? _reason;
  String _detail = '';
  String? _message;
  Uint8List? _evidence;
  bool _sending = false;
  bool _reported = false;

  bool get _isConversationReport => widget.conversationId != null;

  Future<void> _pickEvidence() async {
    if (_sending) return;
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      );
      if (file == null || !mounted) return;
      if (await file.length() > 20 * 1024 * 1024) {
        throw const FormatException('La imagen supera 20 MiB.');
      }
      final jpeg = await compute(compressProof, await file.readAsBytes());
      if (mounted) setState(() => _evidence = jpeg);
    } on FormatException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } on Exception {
      if (mounted) setState(() => _message = 'No se pudo abrir la captura.');
    }
  }

  Future<void> _send() async {
    if (_sending || !_form.currentState!.validate()) return;
    final evidence = _evidence;
    if (evidence == null) {
      setState(() => _message = 'Adjunta una captura como prueba del reporte.');
      return;
    }
    setState(() {
      _sending = true;
      _message = null;
    });
    final listing = widget.listing;
    final docId = _isConversationReport
        ? 'conv_${widget.conversationId}_${widget.uid}'
        : '${listing.id}_${widget.uid}';
    final report = firestore.collection('reportes').doc(docId);
    try {
      await report.set({
        'anuncioId': listing.id,
        'propietarioUid': listing.sellerId ?? widget.reportedUid ?? '',
        if (_isConversationReport) 'conversacionId': widget.conversationId,
        if (_isConversationReport && widget.reportedUid != null)
          'reportadoUid': widget.reportedUid,
        'reportanteUid': widget.uid,
        'motivo': _reason,
        'detalle': _detail.trim(),
        'evidencia': encodeProofPhoto(evidence),
        'estado': 'pending',
        'creadoEn': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        setState(() {
          _reported = true;
          _message = 'El SuperUsuario recibió tu reporte con las pruebas.';
        });
      }
    } on FirebaseException catch (error) {
      var exists = false;
      if (error.code == 'permission-denied') {
        try {
          exists = (await report.get(
            const GetOptions(source: Source.server),
          )).exists;
        } on FirebaseException {
          exists = false;
        }
      }
      if (mounted) {
        setState(() {
          _reported = exists;
          _message = exists
              ? 'Ya enviaste un reporte para este caso.'
              : 'No se pudo enviar el reporte. Verifica la conexión o que el anuncio siga activo.';
        });
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final blockedOwnListing =
        !_isConversationReport && widget.listing.sellerId == widget.uid;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isConversationReport
              ? 'Reportar conversación'
              : 'Reportar anuncio',
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: marketplaceCrimson.withValues(alpha: .1),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.flag_outlined,
                            color: marketplaceCrimson,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.listing.title,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                _isConversationReport
                                    ? 'Adjunta el motivo escrito y una captura de la conversación.'
                                    : 'Explica el motivo y adjunta una captura como prueba.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (blockedOwnListing)
                  const MarketplaceNotice(
                    title: 'Este es tu propio anuncio',
                    description:
                        'Puedes editarlo, pausarlo o eliminarlo desde Mis publicaciones.',
                    icon: Icons.inventory_2_outlined,
                  )
                else if (!_reported) ...[
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Categoría del reporte',
                      prefixIcon: Icon(Icons.report_problem_outlined),
                    ),
                    items: [
                      for (final reason in _reasons)
                        DropdownMenuItem(value: reason, child: Text(reason)),
                    ],
                    validator: (value) =>
                        value == null ? 'Selecciona un motivo.' : null,
                    onChanged: _sending ? null : (value) => _reason = value,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    enabled: !_sending,
                    decoration: const InputDecoration(
                      labelText: 'Explica por qué reportas (obligatorio)',
                      hintText:
                          'Describe qué ocurrió y qué muestra tu captura...',
                      alignLabelWithHint: true,
                    ),
                    maxLength: 500,
                    minLines: 3,
                    maxLines: 5,
                    onChanged: (value) => _detail = value,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Escribe el motivo detallado del reporte.'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  if (_evidence case final evidence?) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.memory(
                        evidence,
                        height: 210,
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  OutlinedButton.icon(
                    onPressed: _sending ? null : _pickEvidence,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(
                      _evidence == null
                          ? 'Adjuntar captura de prueba (obligatoria)'
                          : 'Cambiar captura de prueba',
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: marketplaceCrimson,
                    ),
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                    label: Text(_sending ? 'Enviando…' : 'Enviar reporte'),
                  ),
                ],
                if (_message case final message?) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _reported
                          ? marketplaceTeal.withValues(alpha: .1)
                          : marketplaceCrimson.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      message,
                      style: TextStyle(
                        color: _reported ? marketplaceTeal : marketplaceCrimson,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                if (_reported) ...[
                  const SizedBox(height: 12),
                  FilledButton.tonal(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Volver'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
