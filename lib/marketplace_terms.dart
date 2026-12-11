import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'firebase_connection.dart';
import 'marketplace_theme.dart';

const _termsCollection = 'configuracion';
const _termsDocument = 'terminos';
const maxTermsLength = 12000;

int? pendingRegistrationTermsVersion;
Map<String, String>? pendingRegistrationPersonalData;

const _defaultTerms = '''1. Publicaciones y propiedad
Publica equipos que te pertenecen. Describe el equipo, su estado y su precio con datos veraces. Usa fotos del equipo y presenta un comprobante auténtico.

2. Artículos y conductas prohibidas
Se prohíben los artículos robados, falsificados o ilegales, las armas, municiones, drogas y materiales peligrosos. También se prohíben las estafas, las amenazas, el acoso, la discriminación, el contenido sexual explícito y la publicación de datos ajenos sin permiso.

3. Datos de verificación
Evita incluir datos personales, serie o IMEI en el anuncio. El vendedor y el SuperUsuario pueden consultar el comprobante y los identificadores de propiedad durante la revisión privada.

4. Solicitudes de compra
Comprador y vendedor acuerdan la entrega y el pago. ReUsa Cocha registra las solicitudes y sus estados. Examina el equipo y confirma las condiciones antes de pagar.

5. Revisión y reportes
El SuperUsuario revisa las publicaciones, puede pedir correcciones, rechazar o retirar anuncios y suspender cuentas por infracciones. Puedes reportar anuncios desde su ficha.

6. Datos de la cuenta y ubicación
El CI, la fecha de nacimiento y la dirección se guardan en un documento privado que solo puede consultar la cuenta titular; nunca se publican con los anuncios. El correo y los datos básicos del perfil solo se usan para la cuenta y su administración. La ubicación del anuncio se muestra de forma aproximada para calcular distancias. No marques tu domicilio exacto en el mapa.''';

class MarketplaceTermsDocument {
  const MarketplaceTermsDocument({required this.version, required this.text});

  final int version;
  final String text;
}

Future<MarketplaceTermsDocument> loadMarketplaceTerms() async {
  final snapshot = await firestore
      .collection(_termsCollection)
      .doc(_termsDocument)
      .get();
  final data = snapshot.data();
  final version = data?['version'];
  final text = data?['contenido'];
  return MarketplaceTermsDocument(
    version: version is int && version > 0 ? version : 1,
    text: text is String && text.trim().isNotEmpty ? text : _defaultTerms,
  );
}

Future<int?> showRegistrationTerms(BuildContext context) async {
  final terms = await loadMarketplaceTerms();
  if (!context.mounted) return null;
  return showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Términos y condiciones'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(child: SelectableText(terms.text)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Ahora no'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(terms.version),
          child: const Text('Aceptar y continuar'),
        ),
      ],
    ),
  );
}

Future<void> showMarketplaceTerms(
  BuildContext context, {
  bool canEdit = false,
  String? uid,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    builder: (_) => MarketplaceTermsPage(canEdit: canEdit, uid: uid),
  ),
);

class MarketplaceTermsPage extends StatefulWidget {
  const MarketplaceTermsPage({super.key, this.canEdit = false, this.uid});

  final bool canEdit;
  final String? uid;

  @override
  State<MarketplaceTermsPage> createState() => _MarketplaceTermsPageState();
}

class _MarketplaceTermsPageState extends State<MarketplaceTermsPage> {
  final _form = GlobalKey<FormState>();
  final _content = TextEditingController();
  late Future<MarketplaceTermsDocument> _terms = loadMarketplaceTerms();
  bool _editing = false;
  bool _saving = false;

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  void _beginEdit(MarketplaceTermsDocument terms) {
    _content.text = terms.text;
    setState(() => _editing = true);
  }

  Future<void> _save(int previousVersion) async {
    if (_saving || !_form.currentState!.validate()) return;
    final uid = widget.uid;
    if (uid == null || uid.isEmpty) return;
    setState(() => _saving = true);
    try {
      final nextVersion = previousVersion + 1;
      await firestore.collection(_termsCollection).doc(_termsDocument).set({
        'version': nextVersion,
        'contenido': _content.text.trim(),
        'actualizadoEn': FieldValue.serverTimestamp(),
        'actualizadoPor': uid,
      });
      if (!mounted) return;
      setState(() {
        _editing = false;
        _terms = loadMarketplaceTerms();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Términos y condiciones actualizados.')),
      );
    } on FirebaseException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.code == 'permission-denied'
                ? 'Firebase rechazó el cambio. Confirma que tu rol sea SuperUsuario y que las reglas estén publicadas.'
                : 'No se pudieron guardar los cambios. Revisa la conexión.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Términos y condiciones')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: FutureBuilder(
          future: _terms,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return MarketplaceNotice(
                title: 'No se pudieron cargar los términos',
                description: 'Comprueba la conexión e inténtalo de nuevo.',
                icon: Icons.cloud_off_outlined,
                actions: [
                  OutlinedButton(
                    onPressed: () =>
                        setState(() => _terms = loadMarketplaceTerms()),
                    child: const Text('Reintentar'),
                  ),
                ],
              );
            }
            final terms = snapshot.data;
            if (terms == null) {
              return const MarketplaceNotice(
                title: 'Cargando términos y condiciones',
                loading: true,
              );
            }
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [marketplaceEvergreen, marketplaceTeal],
                    ),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.policy_outlined,
                        color: Color(0xFFBFEAD4),
                        size: 32,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Reglas del marketplace',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(color: Colors.white),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Versión ${terms.version}',
                        style: const TextStyle(color: Color(0xFFD0F1DF)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                if (_editing)
                  Form(
                    key: _form,
                    child: TextFormField(
                      controller: _content,
                      enabled: !_saving,
                      minLines: 12,
                      maxLines: 24,
                      maxLength: maxTermsLength,
                      decoration: const InputDecoration(
                        labelText: 'Texto de términos y condiciones',
                        alignLabelWithHint: true,
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Escribe el contenido de los términos.';
                        }
                        if (value.trim().length > maxTermsLength) {
                          return 'El contenido supera el límite permitido.';
                        }
                        return null;
                      },
                    ),
                  )
                else
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: SelectableText(
                        terms.text,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                  ),
                if (widget.canEdit) ...[
                  const SizedBox(height: 16),
                  if (_editing)
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: _saving
                              ? null
                              : () => setState(() => _editing = false),
                          child: const Text('Cancelar'),
                        ),
                        FilledButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _save(terms.version),
                          icon: const Icon(Icons.save_outlined),
                          label: Text(
                            _saving ? 'Guardando…' : 'Guardar cambios',
                          ),
                        ),
                      ],
                    )
                  else
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.tonalIcon(
                        onPressed: () => _beginEdit(terms),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Editar términos'),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    ),
  );
}
