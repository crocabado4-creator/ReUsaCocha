import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'firebase_connection.dart';
import 'listing.dart';
import 'marketplace_theme.dart';

enum _PurchaseStatus {
  pending('Pendiente'),
  accepted('Aceptada · Equipo reservado'),
  rejected('Rechazada'),
  cancelled('Cancelada'),
  sold('Venta concretada');

  const _PurchaseStatus(this.label);

  final String label;
}

enum _PurchaseAction {
  accept(
    _PurchaseStatus.pending,
    _PurchaseStatus.accepted,
    'Aceptar y reservar',
    'El equipo se retirará del catálogo mientras concretas la venta.',
  ),
  reserve(
    _PurchaseStatus.accepted,
    _PurchaseStatus.accepted,
    'Reservar equipo',
    'El equipo se retirará del catálogo y quedará reservado para esta solicitud.',
  ),
  reject(
    _PurchaseStatus.pending,
    _PurchaseStatus.rejected,
    'Rechazar',
    'La solicitud quedará cerrada.',
  ),
  cancel(
    _PurchaseStatus.pending,
    _PurchaseStatus.cancelled,
    'Cancelar solicitud',
    'La solicitud quedará cerrada.',
  ),
  complete(
    _PurchaseStatus.accepted,
    _PurchaseStatus.sold,
    'Marcar como vendido',
    'Confirma que el pago y la entrega se completaron.',
  );

  const _PurchaseAction(this.before, this.after, this.label, this.description);

  final _PurchaseStatus before;
  final _PurchaseStatus after;
  final String label;
  final String description;

  bool get reserves => after == _PurchaseStatus.accepted;
  bool get updatesListing => reserves || this == complete;
}

class _Purchase {
  const _Purchase(this.id, this.data);

  final String id;
  final Map<String, dynamic> data;

  bool get isLegacy =>
      !data.containsKey('anuncioId') && data['listingId'] is String;
  String? get listingId {
    final id = data[isLegacy ? 'listingId' : 'anuncioId'];
    return id is String && id.isNotEmpty && !id.contains('/') ? id : null;
  }

  _PurchaseStatus? get status =>
      _PurchaseStatus.values.asNameMap()[data['estado']];

  int get createdAt => switch (data['creadoEn']) {
    final Timestamp date => date.millisecondsSinceEpoch,
    _ => 0,
  };

  bool hasSeller(Map<String, dynamic>? listing) =>
      listing != null &&
      data['vendedorUid'] is String &&
      listing['propietarioUid'] == data['vendedorUid'];

  bool matchesListing(Map<String, dynamic> rawListing) {
    if (!hasSeller(rawListing)) return false;
    if (isLegacy) return true;
    final listing = Listing(listingId ?? '', rawListing);
    return (rawListing['version'] ?? 0) == data['versionAnuncio'] &&
        listing.title == data['titulo'] &&
        listing.priceInCents == data['precioCentavos'];
  }
}

class PurchaseRequestPage extends StatefulWidget {
  const PurchaseRequestPage({
    super.key,
    required this.uid,
    required this.listingId,
  });

  final String uid;
  final String listingId;

  @override
  State<PurchaseRequestPage> createState() => _PurchaseRequestPageState();
}

class _PurchaseRequestPageState extends State<PurchaseRequestPage> {
  final _message = TextEditingController();
  late final _listing = firestore.collection('listings').doc(widget.listingId);
  late final _purchases = firestore.collection('solicitudesCompra');
  late final _request = _purchases.doc('${widget.listingId}_${widget.uid}');
  late final _requests = _request.snapshots();
  late final _legacyQuery = _purchases
      .where('compradorUid', isEqualTo: widget.uid)
      .where('listingId', isEqualTo: widget.listingId);
  late final _legacyRequests = _legacyQuery.snapshots();
  late final _listings = _listing.snapshots();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send(Listing listing, int version) async {
    if (_sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final confirmed = await _confirm(
        context,
        'Enviar solicitud',
        'Solicitarás ${listing.title} por Bs ${formatPrice(listing.priceInCents!)}.',
      );
      if (confirmed == null || !mounted) return;
      final message = _message.text.trim();
      final previous = await _legacyQuery
          .limit(1)
          .get(const GetOptions(source: Source.server));
      if (previous.docs.isNotEmpty) return;
      await firestore.runTransaction((transaction) async {
        if ((await transaction.get(_request)).exists) return;
        final current = (await transaction.get(_listing)).data();
        if (current == null) throw StateError('El anuncio cambió.');
        final latest = Listing(_listing.id, current);
        if (latest.status != ListingStatus.approved ||
            latest.sellerId != listing.sellerId ||
            latest.title != listing.title ||
            latest.priceInCents != listing.priceInCents ||
            (current['version'] ?? 0) != version) {
          throw StateError('El anuncio cambió.');
        }
        transaction.set(_request, {
          'anuncioId': _listing.id,
          'compradorUid': widget.uid,
          'vendedorUid': listing.sellerId,
          'titulo': listing.title,
          'precioCentavos': listing.priceInCents,
          'versionAnuncio': version,
          'mensaje': message,
          'estado': _PurchaseStatus.pending.name,
          'creadoEn': FieldValue.serverTimestamp(),
        });
      });
    } on StateError {
      if (mounted) {
        setState(
          () => _error = 'El anuncio cambió. Revisa la ficha del equipo.',
        );
      }
    } on FirebaseException catch (error) {
      if (mounted) setState(() => _error = _purchaseError(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _requestHistory(Iterable<_Purchase> purchases) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      for (final purchase in purchases)
        _PurchaseCard(key: ValueKey(purchase.id), purchase: purchase),
    ],
  );

  Widget _form() => StreamBuilder(
    stream: _listings,
    builder: (context, ad) {
      if (ad.hasError || (ad.hasData && !ad.data!.exists)) {
        return const MarketplaceNotice(
          title: 'Este anuncio ya no está disponible',
          icon: Icons.inventory_2_outlined,
        );
      }
      final rawListing = ad.data?.data();
      if (rawListing == null) {
        return const MarketplaceNotice(
          title: 'Cargando el anuncio',
          loading: true,
        );
      }
      final listing = Listing(_listing.id, rawListing);
      final price = listing.priceInCents;
      if (listing.status != ListingStatus.approved ||
          listing.sellerId == null ||
          listing.sellerId == widget.uid ||
          price == null ||
          price < 1 ||
          price > 999999999) {
        return const MarketplaceNotice(
          title: 'Este anuncio no admite solicitudes de compra',
          icon: Icons.shopping_bag_outlined,
        );
      }
      final version = rawListing['version'];
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                listing.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text('Bs ${formatPrice(price)}'),
              const SizedBox(height: 16),
              TextField(
                controller: _message,
                enabled: !_sending,
                decoration: const InputDecoration(
                  labelText: 'Mensaje para el vendedor (opcional)',
                  helperText: 'Puedes incluir un contacto para coordinar.',
                  helperMaxLines: 2,
                ),
                minLines: 2,
                maxLines: 4,
                maxLength: 500,
              ),
              const Text('El pago y la entrega se coordinan entre las partes.'),
              if (_error case final error?) Text(error),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _sending
                    ? null
                    : () => _send(listing, version is int ? version : 0),
                child: Text(_sending ? 'Enviando…' : 'Enviar solicitud'),
              ),
            ],
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Solicitar compra')),
    body: StreamBuilder(
      stream: _requests,
      builder: (context, request) {
        if (request.hasError) {
          return const MarketplaceNotice(
            title: 'No se pudo consultar la solicitud de compra',
            description:
                'Vuelve a la ficha del equipo para intentarlo de nuevo.',
            icon: Icons.sync_problem_outlined,
          );
        }
        if (!request.hasData) {
          return const MarketplaceNotice(
            title: 'Consultando solicitudes',
            loading: true,
          );
        }
        if (request.data!.data() case final data?) {
          return _requestHistory([_Purchase(_request.id, data)]);
        }
        return StreamBuilder(
          stream: _legacyRequests,
          builder: (context, legacy) {
            if (legacy.hasError) {
              return const MarketplaceNotice(
                title: 'No se pudieron consultar las solicitudes previas',
                description:
                    'Vuelve a la ficha del equipo para intentarlo de nuevo.',
                icon: Icons.sync_problem_outlined,
              );
            }
            final previous = legacy.data?.docs;
            if (previous == null) {
              return const MarketplaceNotice(
                title: 'Consultando solicitudes',
                loading: true,
              );
            }
            if (previous.isEmpty) return _form();
            final purchases = [
              for (final request in previous)
                _Purchase(request.id, request.data()),
            ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
            return _requestHistory(purchases);
          },
        );
      },
    ),
  );
}

class PurchaseRequestsPage extends StatefulWidget {
  const PurchaseRequestsPage({super.key, required this.uid});

  final String uid;

  @override
  State<PurchaseRequestsPage> createState() => _PurchaseRequestsPageState();
}

class _PurchaseRequestsPageState extends State<PurchaseRequestsPage> {
  late final _requests = firestore.collection('solicitudesCompra');
  late var _incoming = _watchRequests('vendedorUid');
  late var _outgoing = _watchRequests('compradorUid');
  final _saving = <String>{};

  Stream<QuerySnapshot<Map<String, dynamic>>> _watchRequests(
    String participant,
  ) => _requests.where(participant, isEqualTo: widget.uid).snapshots();

  Future<void> _decide(
    DocumentReference<Map<String, dynamic>> reference,
    _PurchaseAction action,
  ) async {
    if (_saving.contains(reference.id)) return;
    setState(() => _saving.add(reference.id));
    try {
      final response = await _confirm(
        context,
        action.label,
        action.description,
        allowResponse: action.reserves,
      );
      if (response == null || !mounted) return;
      final change = {
        'estado': action.after.name,
        'actualizadoEn': FieldValue.serverTimestamp(),
        if (action.reserves && response.isNotEmpty)
          'respuestaVendedor': response,
      };
      if (!action.updatesListing) {
        await reference.update(change);
        return;
      }

      await firestore.runTransaction((transaction) async {
        final data = (await transaction.get(reference)).data();
        if (data == null || data['vendedorUid'] != widget.uid) {
          throw StateError('La solicitud cambió.');
        }
        final purchase = _Purchase(reference.id, data);
        final id = purchase.listingId;
        if (id == null ||
            purchase.status != action.before ||
            (action == _PurchaseAction.reserve && !purchase.isLegacy)) {
          throw StateError('La solicitud cambió.');
        }
        final listing = firestore.collection('listings').doc(id);
        final current = (await transaction.get(listing)).data();
        final prior = action.reserves
            ? ListingStatus.approved
            : ListingStatus.reserved;
        if (current == null ||
            current['estado'] != prior.name ||
            !purchase.matchesListing(current) ||
            (!action.reserves &&
                current['solicitudAceptadaId'] != reference.id)) {
          throw StateError('El anuncio cambió.');
        }
        final next = action.reserves
            ? ListingStatus.reserved
            : ListingStatus.sold;
        transaction.update(listing, {
          'estado': next.name,
          if (action.reserves) 'solicitudAceptadaId': reference.id,
          'actualizadoEn': FieldValue.serverTimestamp(),
        });
        transaction.update(reference, change);
      });
    } on StateError {
      _showError('La solicitud o el anuncio cambiaron.');
    } on FirebaseException catch (error) {
      _showError(_purchaseError(error));
    } finally {
      if (mounted) setState(() => _saving.remove(reference.id));
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  List<Widget> _actions(
    DocumentReference<Map<String, dynamic>> reference,
    _Purchase purchase,
    Map<String, dynamic>? listing, {
    required bool incoming,
  }) {
    final pending = purchase.status == _PurchaseStatus.pending;
    final accepted = purchase.status == _PurchaseStatus.accepted;
    final available =
        !purchase.isLegacy || listing?['estado'] == ListingStatus.approved.name;
    final reserved =
        !purchase.isLegacy ||
        (listing?['estado'] == ListingStatus.reserved.name &&
            listing?['solicitudAceptadaId'] == purchase.id);

    return [
      if (incoming && pending && available)
        _button(reference, _PurchaseAction.accept),
      if (incoming && pending) _button(reference, _PurchaseAction.reject),
      if (!incoming && pending) _button(reference, _PurchaseAction.cancel),
      if (incoming && accepted && purchase.isLegacy && available)
        _button(reference, _PurchaseAction.reserve),
      if (incoming && accepted && reserved)
        _button(reference, _PurchaseAction.complete),
    ];
  }

  Widget _button(
    DocumentReference<Map<String, dynamic>> reference,
    _PurchaseAction action,
  ) {
    final onPressed = _saving.contains(reference.id)
        ? null
        : () => _decide(reference, action);
    final label = Text(action.label);
    return action.updatesListing
        ? FilledButton.tonal(onPressed: onPressed, child: label)
        : TextButton(onPressed: onPressed, child: label);
  }

  Widget _requestList({required bool incoming}) => StreamBuilder(
    stream: incoming ? _incoming : _outgoing,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return MarketplaceNotice(
          title: 'No se pudieron cargar las solicitudes',
          icon: Icons.sync_problem_outlined,
          actions: [
            OutlinedButton(
              onPressed: () => setState(() {
                if (incoming) {
                  _incoming = _watchRequests('vendedorUid');
                } else {
                  _outgoing = _watchRequests('compradorUid');
                }
              }),
              child: const Text('Reintentar'),
            ),
          ],
        );
      }
      final docs = snapshot.data?.docs;
      if (docs == null) {
        return const MarketplaceNotice(
          title: 'Cargando solicitudes',
          loading: true,
        );
      }
      final requests =
          [
            for (final request in docs)
              (
                reference: request.reference,
                purchase: _Purchase(request.id, request.data()),
              ),
          ]..sort(
            (left, right) =>
                right.purchase.createdAt.compareTo(left.purchase.createdAt),
          );
      if (requests.isEmpty) {
        return MarketplaceNotice(
          title: incoming
              ? 'No tienes solicitudes recibidas'
              : 'No has enviado solicitudes',
          description: incoming
              ? 'Las solicitudes de tus anuncios aparecerán aquí.'
              : 'Solicita la compra de un equipo desde su ficha en el catálogo.',
          icon: Icons.shopping_bag_outlined,
        );
      }
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: requests.length,
            itemBuilder: (context, index) {
              final (:reference, :purchase) = requests[index];
              return _PurchaseCard(
                key: ValueKey(purchase.id),
                purchase: purchase,
                actions: (listing) =>
                    _actions(reference, purchase, listing, incoming: incoming),
              );
            },
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Solicitudes de compra'),
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Recibidas'),
            Tab(text: 'Enviadas'),
          ],
        ),
      ),
      body: TabBarView(
        children: [_requestList(incoming: true), _requestList(incoming: false)],
      ),
    ),
  );
}

class _PurchaseCard extends StatefulWidget {
  const _PurchaseCard({super.key, required this.purchase, this.actions});

  final _Purchase purchase;
  final List<Widget> Function(Map<String, dynamic>? listing)? actions;

  @override
  State<_PurchaseCard> createState() => _PurchaseCardState();
}

class _PurchaseCardState extends State<_PurchaseCard> {
  late var _linkedListing = _watchListing();

  Stream<DocumentSnapshot<Map<String, dynamic>>>? _watchListing() {
    final purchase = widget.purchase;
    final id = purchase.listingId;
    return purchase.isLegacy && id != null
        ? firestore.collection('listings').doc(id).snapshots()
        : null;
  }

  @override
  void didUpdateWidget(covariant _PurchaseCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.purchase.listingId != widget.purchase.listingId ||
        oldWidget.purchase.isLegacy != widget.purchase.isLegacy) {
      _linkedListing = _watchListing();
    }
  }

  @override
  Widget build(BuildContext context) {
    final watch = _linkedListing;
    if (watch == null) return _card(context, null);
    return StreamBuilder(
      stream: watch,
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        return _card(
          context,
          widget.purchase.hasSeller(data) ? data : null,
          loadingListing: snapshot.connectionState == ConnectionState.waiting,
        );
      },
    );
  }

  Widget _card(
    BuildContext context,
    Map<String, dynamic>? linkedData, {
    bool loadingListing = false,
  }) {
    final purchase = widget.purchase;
    final data = purchase.data;
    final status = purchase.status;
    final linked = linkedData == null
        ? null
        : Listing(purchase.listingId!, linkedData);
    final title = data['titulo'] is String
        ? data['titulo'] as String
        : linked?.title;
    final price = data['precioCentavos'] is int
        ? data['precioCentavos'] as int
        : linked?.priceInCents;
    final actions = widget.actions?.call(linkedData) ?? const [];
    final tone = switch (status) {
      _PurchaseStatus.accepted || _PurchaseStatus.sold => marketplaceTeal,
      _PurchaseStatus.pending => const Color(0xFF8B511B),
      _PurchaseStatus.rejected ||
      _PurchaseStatus.cancelled => const Color(0xFFA83940),
      _ => marketplaceInk,
    };
    final statusLabel =
        purchase.isLegacy &&
            status == _PurchaseStatus.accepted &&
            (linked?.status != ListingStatus.reserved ||
                linkedData?['solicitudAceptadaId'] != purchase.id)
        ? 'Aceptada'
        : status?.label ?? 'Estado desconocido';
    final legacyNotice = switch (linked?.status) {
      null =>
        loadingListing
            ? 'Consultando la ficha del equipo…'
            : 'La ficha del equipo no está disponible.',
      ListingStatus.approved when status == _PurchaseStatus.accepted =>
        'El equipo sigue disponible en el catálogo.',
      ListingStatus.reserved
          when linkedData?['solicitudAceptadaId'] != purchase.id =>
        'El equipo está reservado con otra solicitud.',
      ListingStatus.sold when status != _PurchaseStatus.sold =>
        'El equipo figura como vendido.',
      _ => null,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title ?? 'Equipo de la solicitud',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (price != null)
                  Text(
                    purchase.isLegacy
                        ? 'Precio actual · Bs ${formatPrice(price)}'
                        : 'Bs ${formatPrice(price)}',
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: tone.withValues(alpha: .10),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: tone,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (purchase.isLegacy && legacyNotice != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(legacyNotice),
              ),
            if (data['mensaje'] case final String message
                when message.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text('Mensaje del comprador'),
              SelectableText(message),
            ],
            if (data['respuestaVendedor'] case final String response
                when response.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text('Respuesta del vendedor'),
              SelectableText(response),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: actions),
            ],
          ],
        ),
      ),
    );
  }
}

Future<String?> _confirm(
  BuildContext context,
  String title,
  String description, {
  bool allowResponse = false,
}) {
  var response = '';
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(description),
          if (allowResponse) ...[
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Respuesta para el comprador (opcional)',
                helperText: 'Puedes proponer la entrega o dejar un contacto.',
                helperMaxLines: 2,
              ),
              minLines: 2,
              maxLines: 4,
              maxLength: 500,
              onChanged: (value) => response = value.trim(),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Volver'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(response),
          child: const Text('Confirmar'),
        ),
      ],
    ),
  );
}

String _purchaseError(FirebaseException error) =>
    error.code == 'permission-denied'
    ? 'La operación ya no está disponible o tu cuenta no tiene permiso.'
    : 'No se pudo completar la operación. Revisa la conexión e intenta de nuevo.';
