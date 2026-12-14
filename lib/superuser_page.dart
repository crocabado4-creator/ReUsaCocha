import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'firebase_connection.dart';
import 'listing.dart';
import 'listing_photo.dart';
import 'marketplace_terms.dart';
import 'marketplace_theme.dart';

typedef _Document = QueryDocumentSnapshot<Map<String, dynamic>>;
typedef _Decision = ({String status, String reason});

String? _reportListingId(Map<String, dynamic> data) {
  final id = data['anuncioId'] ?? data['listingId'];
  return id is String && id.isNotEmpty ? id : null;
}

String _normalizeSearch(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll(RegExp('[úü]'), 'u');

const _forest = marketplaceEvergreen;
const _teal = marketplaceTeal;
const _indigo = marketplaceIndigo;
const _amber = marketplaceAmber;
const _brick = marketplaceCrimson;
const _violet = marketplaceViolet;

class SuperuserPage extends StatefulWidget {
  const SuperuserPage({
    super.key,
    required this.uid,
    this.initialListingId,
    this.showAsHome = false,
  });

  final String uid;
  final String? initialListingId;
  final bool showAsHome;

  @override
  State<SuperuserPage> createState() => _SuperuserPageState();
}

class _SuperuserPageState extends State<SuperuserPage>
    with SingleTickerProviderStateMixin {
  final FirebaseFirestore? _db = maybeFirestore;
  CollectionReference<Map<String, dynamic>>? get _listings =>
      _db?.collection('listings');
  CollectionReference<Map<String, dynamic>>? get _proofs =>
      _db?.collection('revisionesPropiedad');
  CollectionReference<Map<String, dynamic>>? get _reportCollection =>
      _db?.collection('reportes');
  CollectionReference<Map<String, dynamic>>? get _profiles =>
      _db?.collection('usuarios');
  CollectionReference<Map<String, dynamic>>? get _recoveryCollection =>
      _db?.collection('solicitudesRecuperacion');
  late final _tabs = TabController(length: 5, vsync: this);
  ({String uid, String email})? _ownerFilter;
  ListingStatus? _statusFilter;
  String? _categoryFilter;
  String? _departmentFilter;
  String _listingSearch = '';
  String _reportSearch = '';
  String _reportStatusFilter = 'all';
  String _reportTypeFilter = 'all';
  String _userSearch = '';
  String _userStatusFilter = 'all';
  String _recoveryFilter = 'all';
  late var _listed = _listingStream(_statusFilter);
  late var _allListingsForCount = _collectionStream(_listings);
  late var _reports = _collectionStream(_reportCollection);
  late var _users = _collectionStream(_profiles);
  late var _recoveries = _collectionStream(_recoveryCollection);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final initialId = widget.initialListingId;
    if (initialId != null && initialId.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _tabs.animateTo(1);
          _openListing(initialId);
        }
      });
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> _collectionStream(
    CollectionReference<Map<String, dynamic>>? collection,
  ) =>
      collection?.snapshots(includeMetadataChanges: true) ??
      const Stream.empty();

  Stream<QuerySnapshot<Map<String, dynamic>>> _listingStream(
    ListingStatus? status,
  ) {
    final listings = _listings;
    if (listings == null) return const Stream.empty();
    if (_ownerFilter case final owner?) {
      return listings
          .where('propietarioUid', isEqualTo: owner.uid)
          .snapshots(includeMetadataChanges: true);
    }
    if (status == null) {
      return listings.snapshots(includeMetadataChanges: true);
    }
    return listings
        .where('estado', isEqualTo: status.name)
        .snapshots(includeMetadataChanges: true);
  }

  void _refresh() {
    setState(() {
      _listed = _listingStream(_statusFilter);
      _allListingsForCount = _collectionStream(_listings);
      _reports = _collectionStream(_reportCollection);
      _users = _collectionStream(_profiles);
      _recoveries = _collectionStream(_recoveryCollection);
    });
  }

  void _filterListings(ListingStatus? status) {
    setState(() {
      _statusFilter = status;
      if (_ownerFilter == null) _listed = _listingStream(status);
    });
  }

  Future<void> _openListing(String id) => _run(() async {
    final db = _db;
    final listings = _listings;
    final proofs = _proofs;
    final profiles = _profiles;
    if (db == null || listings == null || proofs == null || profiles == null) {
      return;
    }
    final ref = listings.doc(id);
    const server = GetOptions(source: Source.server);
    final data = (await ref.get(server)).data();
    if (!mounted) return;
    if (data == null) {
      _message('El anuncio ya no está disponible.');
      return;
    }
    final listing = Listing(id, data);
    final seller = listing.sellerId;
    final canApprove =
        listing.status == ListingStatus.pending && seller != widget.uid;
    final canSuggestCorrections =
        seller != widget.uid &&
        (listing.status == ListingStatus.pending ||
            listing.status == ListingStatus.correctionsRequested ||
            listing.status == ListingStatus.approved ||
            listing.status == ListingStatus.paused);
    final canReject = canSuggestCorrections;
    final canRemove =
        listing.status == ListingStatus.approved ||
        listing.status == ListingStatus.paused ||
        listing.status == ListingStatus.reserved ||
        listing.status == ListingStatus.correctionsRequested;

    final results = await Future.wait([
      proofs.doc(id).get(server),
      if (seller != null) profiles.doc(seller).get(server),
    ]);
    final proof = results.first.data() ?? const {};
    final profile = results.length == 2 ? results.last.data() : null;
    if (!mounted) return;
    final decision = await showDialog<_Decision>(
      context: context,
      builder: (_) => _ListingReviewDialog(
        listing: listing,
        proof: proof,
        sellerProfile: profile,
        canApprove: canApprove,
        canSuggestCorrections: canSuggestCorrections,
        canReject: canReject,
        sellerActive: profile != null && profile['suspendido'] != true,
        canRemove: canRemove,
        onSuspendSeller: seller != null && seller != widget.uid
            ? () => _suspendByUid(seller)
            : null,
      ),
    );
    if (decision == null || !mounted) return;
    await db.runTransaction((transaction) async {
      final current = (await transaction.get(ref)).data();
      _checkUnchanged(current, data, ['estado', 'version']);
      if (decision.status == ListingStatus.removed.name &&
          current?['estado'] == ListingStatus.reserved.name) {
        final purchaseId = current?['solicitudAceptadaId'];
        if (purchaseId is! String || purchaseId.isEmpty) {
          throw FirebaseException(plugin: 'cloud_firestore', code: 'aborted');
        }
        transaction.update(
          db.collection('solicitudesCompra').doc(purchaseId),
          {
            'estado': 'cancelled',
            'actualizadoEn': FieldValue.serverTimestamp(),
          },
        );
      }
      transaction.update(ref, {
        'estado': decision.status,
        'motivoRevision': decision.reason.isEmpty
            ? FieldValue.delete()
            : decision.reason,
        'actualizadoEn': FieldValue.serverTimestamp(),
        'revisadoEn': FieldValue.serverTimestamp(),
        'revisadoPor': widget.uid,
      });
    });
    if (mounted) {
      final feedback = switch (ListingStatus.values.byName(decision.status)) {
        ListingStatus.correctionsRequested =>
          'Correcciones enviadas a las notificaciones del usuario.',
        ListingStatus.rejected =>
          'Publicación rechazada según términos y notificada al usuario.',
        ListingStatus.removed =>
          'Publicación anulada y notificada al usuario.',
        ListingStatus.approved => 'Anuncio aprobado y publicado.',
        _ =>
          'Anuncio actualizado a ${ListingStatus.values.byName(decision.status).label}.',
      };
      _message(feedback);
    }
  });

  Future<void> _resolveReport(_Document report) => _run(() async {
    final data = report.data();
    final listingId = _reportListingId(data);
    final decision = await showDialog<_Decision>(
      context: context,
      builder: (_) => _ReasonDialog(
        title: 'Resolver reporte',
        description: [
          '${data['motivo'] ?? 'Reporte'}',
          if (data['detalle'] case final String detail when detail.isNotEmpty)
            detail,
          if (listingId != null) 'Anuncio $listingId',
        ].join('\n'),
        label: 'Resolución para el registro',
        quickSuggestions: const [
          'Se anuló el anuncio infractor por incumplir los términos.',
          'Se suspendió la cuenta tras verificar las pruebas.',
          'Se revisó el caso y no infringe los términos y condiciones.',
        ],
        choices: const {
          'dismissed': 'Desestimar',
          'resolved': 'Marcar resuelto',
        },
      ),
    );
    final db = _db;
    if (decision == null || !mounted || db == null) return;
    final ref = report.reference;
    await db.runTransaction((transaction) async {
      final current = (await transaction.get(ref)).data();
      _checkUnchanged(current, data, ['estado']);
      transaction.update(ref, {
        'estado': decision.status,
        'resolucion': decision.reason,
        'resueltoEn': FieldValue.serverTimestamp(),
        'resueltoPor': widget.uid,
      });
    });
    if (mounted) _message('Resolución registrada.');
  });

  Future<void> _reviewRecovery(_Document request, String status) =>
      _run(() async {
        final db = _db;
        final profiles = _profiles;
        if (db == null || profiles == null) return;
        final data = request.data();
        if (data['estado'] != 'pending') return;
        String? matchedUid;
        if (status == 'approved') {
          final targetEmail =
              (data['email'] is String ? data['email'] as String : '')
                  .trim()
                  .toLowerCase();
          final usersSnap = await profiles.get(
            const GetOptions(source: Source.server),
          );
          for (final userDoc in usersSnap.docs) {
            final userEmail = userDoc.data()['email'];
            if (userEmail is String &&
                userEmail.trim().toLowerCase() == targetEmail) {
              matchedUid = userDoc.id;
              break;
            }
          }
          if (matchedUid == null) {
            if (mounted) {
              _message('No existe una cuenta registrada con ese correo.');
            }
            return;
          }
        }
        await db.runTransaction((transaction) async {
          final current = (await transaction.get(request.reference)).data();
          _checkUnchanged(current, data, ['estado']);
          transaction.update(request.reference, {
            'estado': status,
            'usuarioUid': ?matchedUid,
            'actualizadoEn': FieldValue.serverTimestamp(),
            'revisadoPor': widget.uid,
          });
        });
        if (mounted) {
          _message(
            status == 'approved'
                ? 'Solicitud aceptada. Al usuario le apareció el formulario de verificación.'
                : 'Solicitud rechazada.',
          );
        }
      });

  void _showFullscreenImage(Uint8List bytes, String title) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
              tooltip: 'Cerrar',
            ),
            title: Text(title),
          ),
          body: Center(
            child: InteractiveViewer(
              maxScale: 5,
              child: Image.memory(
                bytes,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    const Text('No se pudo mostrar esta imagen.'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showReportedConversation(String conversationId, String? listingTitle) {
    final db = _db;
    if (db == null) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          listingTitle?.isNotEmpty == true
              ? 'Chat · $listingTitle'
              : 'Conversación reportada',
        ),
        content: SizedBox(
          width: 520,
          height: 400,
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db
                .collection('conversaciones')
                .doc(conversationId)
                .collection('mensajes')
                .orderBy('creadoEn')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(
                  child: Text('No se pudo cargar la conversación.'),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs = snapshot.data!.docs;
              if (docs.isEmpty) {
                return const Center(
                  child: Text('No hay mensajes en esta conversación.'),
                );
              }
              return ListView.separated(
                itemCount: docs.length,
                separatorBuilder: (_, _) => const Divider(height: 12),
                itemBuilder: (_, index) {
                  final msg = docs[index].data();
                  final sender = msg['emisorUid'];
                  final text = msg['texto'];
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      radius: 16,
                      child: Icon(Icons.person_outline, size: 16),
                    ),
                    title: Text(text is String ? text : ''),
                    subtitle: Text(
                      sender is String ? 'UID: $sender' : 'Participante',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }

  void _showUserDetail(_Document userDoc, int listingCount) {
    final data = userDoc.data();
    final email = data['email'] is String ? data['email'] as String : userDoc.id;
    final fullName = [
      data['nombres'],
      data['apellidos'],
    ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' ');
    final suspended = data['suspendido'] == true;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(fullName.isNotEmpty ? fullName : email),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AdminBadge(
                label: suspended ? 'Cuenta suspendida' : 'Cuenta activa',
                color: suspended ? _brick : _teal,
              ),
              const SizedBox(height: 12),
              _detailRow('Correo', email),
              if (data['telefono'] case final String tel when tel.isNotEmpty)
                _detailRow('Celular', tel),
              if (data['departamento'] case final String dept)
                _detailRow('Departamento', dept),
              if (data['zona'] case final String zone when zone.isNotEmpty)
                _detailRow('Zona', zone),
              if (data['radioBusquedaKm'] case final num km)
                _detailRow('Rango de mapa', '${km.toInt()} km'),
              if (data['versionTerminos'] case final int ver)
                _detailRow('Términos aceptados', 'Versión $ver'),
              _detailRow('Publicaciones totales', '$listingCount'),
              if (suspended && data['motivoSuspension'] is String)
                _detailRow(
                  'Motivo de suspensión',
                  data['motivoSuspension'] as String,
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
          FilledButton.tonal(
            onPressed: () {
              Navigator.of(context).pop();
              setState(() {
                _ownerFilter = (uid: userDoc.id, email: email);
                _statusFilter = null;
                _listed = _listingStream(null);
              });
              _tabs.animateTo(1);
            },
            child: const Text('Ver sus anuncios'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 140,
          child: Text(
            '$label:',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(child: SelectableText(value)),
      ],
    ),
  );

  Future<void> _suspendByUid(String targetUid) async {
    final profiles = _profiles;
    if (targetUid == widget.uid || profiles == null) return;
    final snap = await profiles
        .doc(targetUid)
        .get(const GetOptions(source: Source.server));
    if (!mounted) return;
    if (!snap.exists) {
      _message('No se encontró el perfil del usuario.');
      return;
    }
    await _changeSuspensionSnapshot(snap);
  }

  Future<void> _changeSuspension(_Document user) =>
      _run(() => _changeSuspensionSnapshot(user));

  Future<void> _changeSuspensionSnapshot(
    DocumentSnapshot<Map<String, dynamic>> user,
  ) async {
    final data = user.data();
    if (data == null) return;
    final suspended = data['suspendido'] == true;
    String? reason;
    if (suspended) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Reactivar cuenta'),
          content: Text(
            'La cuenta ${data['email']} podrá volver a participar.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Reactivar'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    } else {
      final decision = await showDialog<_Decision>(
        context: context,
        builder: (_) => _ReasonDialog(
          title: 'Suspender cuenta',
          description:
              'La cuenta ${data['email']} perderá acceso a las acciones del marketplace.',
          label: 'Motivo de la suspensión',
          quickSuggestions: const [
            'Incumplimiento reiterado de los términos y condiciones.',
            'Intento de fraude o publicación de artículos prohibidos.',
            'Conducta indebida reportada en conversaciones.',
          ],
          choices: const {'suspended': 'Suspender cuenta'},
        ),
      );
      if (decision == null) return;
      reason = decision.reason;
    }
    final db = _db;
    if (!mounted || db == null) return;
    await db.runTransaction((transaction) async {
      final current = (await transaction.get(user.reference)).data();
      _checkUnchanged(current, data, ['suspendido', 'actualizadoEn']);
      transaction.update(user.reference, {
        'suspendido': !suspended,
        'motivoSuspension': reason ?? FieldValue.delete(),
        'suspendidoEn': suspended
            ? FieldValue.delete()
            : FieldValue.serverTimestamp(),
        'actualizadoEn': FieldValue.serverTimestamp(),
      });
    });
    if (mounted) {
      _message(suspended ? 'Cuenta reactivada.' : 'Cuenta suspendida.');
    }
  }

  void _checkUnchanged(
    Map<String, dynamic>? current,
    Map<String, dynamic> previous,
    List<String> keys,
  ) {
    if (current == null || keys.any((key) => current[key] != previous[key])) {
      throw FirebaseException(plugin: 'cloud_firestore', code: 'aborted');
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on FirebaseException catch (error) {
      if (!mounted) return;
      _message(switch (error.code) {
        'aborted' => 'El estado cambió. Revisa los datos e inténtalo de nuevo.',
        'permission-denied' =>
          'La cuenta o el estado actual impiden completar la acción.',
        _ => 'No se pudo completar la operación. Revisa la conexión.',
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Widget _documentsFromSnapshot(
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
    Widget Function(_Document) buildTile, {
    required IconData icon,
    required String emptyTitle,
    required String emptyMessage,
    int Function(_Document, _Document)? compare,
    bool Function(_Document)? include,
  }) {
    Widget content;
    if (_db == null) {
      content = _AdminNotice(
        key: const ValueKey('empty'),
        icon: icon,
        title: emptyTitle,
        description: emptyMessage,
      );
    } else if (snapshot.hasError) {
      final error = snapshot.error;
      content = _AdminNotice(
        key: const ValueKey('error'),
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron cargar los datos',
        description:
            error is FirebaseException && error.code == 'permission-denied'
            ? 'Firebase rechazó la consulta. Verifica que esta cuenta tenga '
                  'el rol de SuperUsuario y que las reglas estén publicadas.'
            : 'Revisa la conexión con Firebase e inténtalo de nuevo.',
        onRetry: _refresh,
      );
    } else if (snapshot.connectionState == ConnectionState.waiting &&
        !snapshot.hasData) {
      content = const _AdminNotice(
        key: ValueKey('loading'),
        title: 'Cargando datos',
      );
    } else {
      final query = snapshot.data!;
      final docs = query.docs
          .where((doc) => include?.call(doc) ?? true)
          .toList();
      if (docs.isEmpty && query.metadata.isFromCache) {
        content = _AdminNotice(
          key: const ValueKey('cache'),
          icon: Icons.cloud_sync_outlined,
          title: 'Esperando la sincronización',
          description: 'Conéctate a Firebase para consultar los datos.',
          onRetry: _refresh,
        );
      } else if (docs.isEmpty) {
        content = _AdminNotice(
          key: const ValueKey('empty'),
          icon: icon,
          title: emptyTitle,
          description: emptyMessage,
        );
      } else {
        if (compare != null) docs.sort(compare);
        content = ListView.separated(
          key: const ValueKey('data'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: docs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, index) => AnimatedEntrance(
            index: index,
            child: buildTile(docs[index]),
          ),
        );
      }
    }
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      child: content,
    );
  }

  int _newestFirst(_Document first, _Document second, String field) {
    final a = first.data()[field];
    final b = second.data()[field];
    return (b is Timestamp ? b.millisecondsSinceEpoch : 0).compareTo(
      a is Timestamp ? a.millisecondsSinceEpoch : 0,
    );
  }

  int _pendingFirst(_Document first, _Document second, String dateField) {
    final firstPending = first.data()['estado'] == 'pending';
    final secondPending = second.data()['estado'] == 'pending';
    if (firstPending != secondPending) return firstPending ? -1 : 1;
    return _newestFirst(first, second, dateField);
  }

  Widget _notificationsTab(
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> recoverySnap,
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> reportSnap,
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> listingSnap,
  ) {
    if (_db == null) {
      return const _AdminNotice(
        icon: Icons.notifications_none_rounded,
        title: 'Todo al día',
        description:
            'No hay notificaciones pendientes de recuperación, reportes o anuncios por revisar.',
      );
    }
    if (recoverySnap.hasError || reportSnap.hasError || listingSnap.hasError) {
      return _AdminNotice(
        icon: Icons.cloud_off_outlined,
        title: 'No se pudieron cargar las notificaciones',
        description:
            'Verifica las reglas de Firestore e inténtalo de nuevo.',
        onRetry: _refresh,
      );
    }
    if (!recoverySnap.hasData || !reportSnap.hasData || !listingSnap.hasData) {
      return const _AdminNotice(title: 'Cargando notificaciones');
    }
    final pendingRecoveries = recoverySnap.data!.docs
        .where(
          (doc) =>
              doc.data()['estado'] == 'pending' ||
              doc.data()['estado'] == 'failed',
        )
        .toList();
    final pendingReports = reportSnap.data!.docs
        .where((doc) => doc.data()['estado'] == 'pending')
        .toList();
    final pendingListings = listingSnap.data!.docs
        .where((doc) => doc.data()['estado'] == 'pending')
        .toList();

    if (pendingRecoveries.isEmpty &&
        pendingReports.isEmpty &&
        pendingListings.isEmpty) {
      return const _AdminNotice(
        icon: Icons.notifications_none_rounded,
        title: 'Todo al día',
        description:
            'No hay notificaciones pendientes de recuperación, reportes o anuncios por revisar.',
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        if (pendingRecoveries.isNotEmpty) ...[
          _SectionHeader(
            title: 'Solicitudes de recuperación de contraseña',
            count: pendingRecoveries.length,
            color: _amber,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < pendingRecoveries.length; i++) ...[
            AnimatedEntrance(
              index: i,
              child: _recoveryCard(pendingRecoveries[i]),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 10),
        ],
        if (pendingReports.isNotEmpty) ...[
          _SectionHeader(
            title: 'Reportes nuevos por atender',
            count: pendingReports.length,
            color: _brick,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < pendingReports.length; i++) ...[
            AnimatedEntrance(
              index: i,
              child: _reportCard(pendingReports[i]),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 10),
        ],
        if (pendingListings.isNotEmpty) ...[
          _SectionHeader(
            title: 'Publicaciones pendientes de aprobación',
            count: pendingListings.length,
            color: _teal,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < pendingListings.length; i++) ...[
            AnimatedEntrance(
              index: i,
              child: _listingCard(pendingListings[i]),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }

  Widget _listingCard(_Document doc) {
    final item = Listing(doc.id, doc.data());
    final status = item.status;
    final color = switch (status) {
      ListingStatus.pending || ListingStatus.correctionsRequested => _amber,
      ListingStatus.rejected || ListingStatus.removed => _brick,
      ListingStatus.approved => _teal,
      ListingStatus.sold => _violet,
      _ => _indigo,
    };
    final isPending = status == ListingStatus.pending;
    final price = item.priceInCents;
    return _AdminEntry(
      accentColor: color,
      leading: _ListingThumbnail(item: item, color: color),
      title: item.title,
      badge: _AdminBadge(label: status?.label ?? 'Sin estado', color: color),
      details: [
        [
          ?item.category,
          if (price != null) 'Bs ${formatPrice(price)}',
          ?item.department,
          ?item.location,
        ].join(' · '),
        ?item.reviewReason,
      ],
      actions: [
        FilledButton.tonalIcon(
          onPressed: _busy ? null : () => _openListing(doc.id),
          icon: Icon(
            isPending
                ? Icons.fact_check_outlined
                : Icons.visibility_outlined,
          ),
          label: Text(isPending ? 'Revisar' : 'Gestionar'),
        ),
      ],
    );
  }

  Widget _listingTab(
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> listedSnap,
  ) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              decoration: const InputDecoration(
                labelText: 'Buscar anuncio por título, marca, categoría o zona',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) => setState(() => _listingSearch = value),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<ListingStatus?>(
                  value: _statusFilter,
                  hint: const Text('Todos los estados'),
                  borderRadius: BorderRadius.circular(14),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todos los estados'),
                    ),
                    for (final status in ListingStatus.values)
                      DropdownMenuItem(value: status, child: Text(status.label)),
                  ],
                  onChanged: _busy ? null : _filterListings,
                ),
                DropdownButton<String?>(
                  value: _categoryFilter,
                  hint: const Text('Todas las categorías'),
                  borderRadius: BorderRadius.circular(14),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todas las categorías'),
                    ),
                    for (final category in categories)
                      DropdownMenuItem(value: category, child: Text(category)),
                  ],
                  onChanged: _busy
                      ? null
                      : (val) => setState(() => _categoryFilter = val),
                ),
                DropdownButton<String?>(
                  value: _departmentFilter,
                  hint: const Text('Todo Bolivia'),
                  borderRadius: BorderRadius.circular(14),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Todo Bolivia'),
                    ),
                    for (final dept in bolivianDepartments)
                      DropdownMenuItem(value: dept, child: Text(dept)),
                  ],
                  onChanged: _busy
                      ? null
                      : (val) => setState(() => _departmentFilter = val),
                ),
                FilterChip(
                  label: const Text('Por revisar'),
                  selected: _statusFilter == ListingStatus.pending,
                  onSelected: _busy
                      ? null
                      : (selected) => _filterListings(
                          selected ? ListingStatus.pending : null,
                        ),
                ),
                if (_ownerFilter case final owner?)
                  InputChip(
                    label: Text(owner.email, overflow: TextOverflow.ellipsis),
                    onDeleted: _busy
                        ? null
                        : () => setState(() {
                            _ownerFilter = null;
                            _listed = _listingStream(_statusFilter);
                          }),
                  ),
              ],
            ),
          ],
        ),
      ),
      Expanded(
        child: _documentsFromSnapshot(
          listedSnap,
          _listingCard,
          icon: Icons.inventory_2_outlined,
          emptyTitle: 'No hay anuncios con estos filtros',
          emptyMessage:
              'Cambia el estado, categoría o búsqueda para ver más publicaciones.',
          compare: (a, b) => _pendingFirst(a, b, 'actualizadoEn'),
          include: (doc) {
            final item = Listing(doc.id, doc.data());
            if (_statusFilter != null && item.status != _statusFilter) {
              return false;
            }
            if (_categoryFilter != null && item.category != _categoryFilter) {
              return false;
            }
            if (_departmentFilter != null &&
                (item.department ?? 'Cochabamba') != _departmentFilter) {
              return false;
            }
            if (_listingSearch.trim().isEmpty) return true;
            final q = _normalizeSearch(_listingSearch);
            return _normalizeSearch([
              item.title,
              item.description,
              ?item.category,
              ?item.brand,
              ?item.model,
              ?item.department,
              ?item.location,
            ].join(' ')).contains(q);
          },
        ),
      ),
    ],
  );

  Widget _reportCard(_Document report) {
    final data = report.data();
    final status = data['estado'];
    final listingId = _reportListingId(data);
    final conversationId = data['conversacionId'];
    final targetUid = data['reportadoUid'] is String
        ? data['reportadoUid'] as String
        : (data['propietarioUid'] is String
              ? data['propietarioUid'] as String
              : null);
    final evidence = decodeListingPhoto(
      data['evidencia'],
      limit: maxProofBytes,
    );
    final (label, color) = switch (status) {
      'resolved' => ('Resuelto', _teal),
      'dismissed' => ('Desestimado', _indigo),
      'pending' => ('Pendiente', _amber),
      _ => ('Sin estado', _indigo),
    };
    return _AdminEntry(
      accentColor: color,
      leading: evidence == null
          ? _AdminIcon(icon: Icons.flag_outlined, color: color)
          : GestureDetector(
              onTap: () => _showFullscreenImage(evidence, 'Prueba del reporte'),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  evidence,
                  width: 54,
                  height: 54,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _AdminIcon(
                    icon: Icons.broken_image_outlined,
                    color: color,
                  ),
                ),
              ),
            ),
      title:
          '${conversationId is String ? '[Chat] ' : '[Anuncio] '}${data['motivo'] ?? 'Reporte'}',
      badge: _AdminBadge(label: label, color: color),
      details: [
        if (data['detalle'] case final String detail when detail.isNotEmpty)
          detail,
        if (data['resolucion'] case final String resolution)
          'Resolución · $resolution',
      ],
      actions: [
        if (evidence != null)
          TextButton.icon(
            onPressed: () =>
                _showFullscreenImage(evidence, 'Prueba adjunta al reporte'),
            icon: const Icon(Icons.zoom_in_outlined, size: 18),
            label: const Text('Ver captura'),
          ),
        if (conversationId is String && conversationId.isNotEmpty)
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _showReportedConversation(conversationId, null),
            icon: const Icon(Icons.chat_outlined, size: 18),
            label: const Text('Ver chat'),
          ),
        if (listingId != null)
          OutlinedButton(
            onPressed: _busy ? null : () => _openListing(listingId),
            child: const Text('Gestionar anuncio'),
          ),
        if (targetUid != null && targetUid.isNotEmpty && targetUid != widget.uid)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: _brick),
            onPressed: _busy ? null : () => _run(() => _suspendByUid(targetUid)),
            icon: const Icon(Icons.person_off_outlined, size: 18),
            label: const Text('Suspender usuario'),
          ),
        if (status == 'pending')
          FilledButton.tonal(
            onPressed: _busy ? null : () => _resolveReport(report),
            child: const Text('Resolver reporte'),
          ),
      ],
    );
  }

  Widget _reportTab(
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> reportSnap,
  ) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              decoration: const InputDecoration(
                labelText: 'Buscar reporte por motivo o detalle',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) => setState(() => _reportSearch = value),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final entry in const {
                  'all': 'Todos',
                  'pending': 'Pendientes',
                  'resolved': 'Resueltos',
                  'dismissed': 'Desestimados',
                }.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: _reportStatusFilter == entry.key,
                    onSelected: (_) =>
                        setState(() => _reportStatusFilter = entry.key),
                  ),
                const SizedBox(width: 6),
                for (final entry in const {
                  'all': 'Todo origen',
                  'listing': 'Solo anuncios',
                  'chat': 'Solo chats',
                }.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: _reportTypeFilter == entry.key,
                    onSelected: (_) =>
                        setState(() => _reportTypeFilter = entry.key),
                  ),
              ],
            ),
          ],
        ),
      ),
      Expanded(
        child: _documentsFromSnapshot(
          reportSnap,
          _reportCard,
          icon: Icons.flag_outlined,
          emptyTitle: 'No hay reportes en este filtro',
          emptyMessage:
              'Los reportes de anuncios y conversaciones aparecerán aquí.',
          compare: (a, b) => _pendingFirst(a, b, 'creadoEn'),
          include: (doc) {
            final data = doc.data();
            if (_reportStatusFilter != 'all' &&
                data['estado'] != _reportStatusFilter) {
              return false;
            }
            final isChat = data['conversacionId'] is String;
            if (_reportTypeFilter == 'chat' && !isChat) return false;
            if (_reportTypeFilter == 'listing' && isChat) return false;
            if (_reportSearch.trim().isEmpty) return true;
            final q = _normalizeSearch(_reportSearch);
            return _normalizeSearch([
              data['motivo'],
              data['detalle'],
              data['resolucion'],
              data['anuncioId'],
            ].whereType<String>().join(' ')).contains(q);
          },
        ),
      ),
    ],
  );

  Widget _userTab(
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> userSnap,
    List<_Document> allListingDocs,
  ) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              decoration: const InputDecoration(
                labelText: 'Buscar usuario por correo, nombre, celular o zona',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) => setState(() => _userSearch = value),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final entry in const {
                  'all': 'Todos',
                  'active': 'Activos',
                  'suspended': 'Suspendidos',
                }.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: _userStatusFilter == entry.key,
                    onSelected: (_) =>
                        setState(() => _userStatusFilter = entry.key),
                  ),
              ],
            ),
          ],
        ),
      ),
      Expanded(
        child: _documentsFromSnapshot(
          userSnap,
          (user) {
            final data = user.data();
            final suspended = data['suspendido'] == true;
            final ownAccount = user.id == widget.uid;
            final value = data['email'];
            final email = value is String && value.isNotEmpty ? value : user.id;
            final fullName = [
              data['nombres'],
              data['apellidos'],
            ].whereType<String>().where((part) => part.trim().isNotEmpty).join(' ');
            final phone = data['telefono'];
            final area = data['zona'];
            final dept = data['departamento'];
            final userListingsCount = allListingDocs
                .where((ad) => ad.data()['propietarioUid'] == user.id)
                .length;
            final color = suspended ? _brick : _teal;
            return _AdminEntry(
              accentColor: color,
              leading: _AdminIcon(
                icon: suspended
                    ? Icons.person_off_outlined
                    : Icons.person_outline,
                color: color,
              ),
              title: fullName.isNotEmpty ? '$fullName ($email)' : email,
              badge: _AdminBadge(
                label: suspended ? 'Suspendida' : 'Activa',
                color: color,
              ),
              details: [
                if (phone is String && phone.isNotEmpty) 'Celular · $phone',
                if (area is String && area.isNotEmpty)
                  'Ubicación · $area${dept is String ? ', $dept' : ''}',
                'Publicaciones · $userListingsCount',
                if (ownAccount) 'Tu cuenta de SuperAdmin',
                if (suspended && data['motivoSuspension'] is String)
                  'Motivo · ${data['motivoSuspension']}',
              ],
              actions: [
                TextButton.icon(
                  onPressed: () => _showUserDetail(user, userListingsCount),
                  icon: const Icon(Icons.badge_outlined, size: 18),
                  label: const Text('Detalle'),
                ),
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () {
                          setState(() {
                            _ownerFilter = (uid: user.id, email: email);
                            _statusFilter = null;
                            _listed = _listingStream(null);
                          });
                          _tabs.animateTo(1);
                        },
                  child: const Text('Ver anuncios'),
                ),
                if (!ownAccount)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: suspended ? _teal : _brick,
                    ),
                    onPressed: _busy ? null : () => _changeSuspension(user),
                    child: Text(suspended ? 'Reactivar' : 'Suspender'),
                  ),
              ],
            );
          },
          icon: Icons.people_outline,
          emptyTitle: 'No hay usuarios que coincidan',
          emptyMessage:
              'Los perfiles aparecen cuando las cuentas se registran en ReUsa Cocha.',
          compare: (a, b) => '${a.data()['email'] ?? a.id}'.compareTo(
            '${b.data()['email'] ?? b.id}',
          ),
          include: (doc) {
            final data = doc.data();
            final suspended = data['suspendido'] == true;
            if (_userStatusFilter == 'active' && suspended) return false;
            if (_userStatusFilter == 'suspended' && !suspended) return false;
            if (_userSearch.trim().isEmpty) return true;
            final q = _normalizeSearch(_userSearch);
            return _normalizeSearch([
              data['email'],
              data['nombres'],
              data['apellidos'],
              data['telefono'],
              data['zona'],
              data['departamento'],
            ].whereType<String>().join(' ')).contains(q);
          },
        ),
      ),
    ],
  );

  Widget _recoveryCard(_Document request) {
    final data = request.data();
    final status = data['estado'];
    final targetUid = data['usuarioUid'];
    final (label, color) = switch (status) {
      'approved' => ('Aceptada', _forest),
      'verified' => ('Verificada', _teal),
      'failed' => ('Verificación fallida', _brick),
      'rejected' => ('Rechazada', _brick),
      'pending' => ('Pendiente', _amber),
      _ => ('Sin estado', _indigo),
    };
    return _AdminEntry(
      accentColor: color,
      leading: _AdminIcon(icon: Icons.lock_reset_outlined, color: color),
      title: data['email'] is String ? data['email'] as String : 'Cuenta',
      badge: _AdminBadge(label: label, color: color),
      details: [
        'Solicitud · ${request.id}',
        if (status == 'pending')
          'El usuario espera que aceptes para llenar su formulario de verificación.',
        if (status == 'approved')
          'Aceptada · el usuario debe verificar nombre, apellido, CI, celular y nacimiento.',
        if (status == 'verified')
          'Identidad verificada correctamente · pasó a nueva contraseña.',
        if (status == 'failed')
          'Falló los datos personales en el formulario de recuperación.',
      ],
      actions: [
        if (status == 'pending') ...[
          OutlinedButton(
            onPressed: _busy ? null : () => _reviewRecovery(request, 'rejected'),
            child: const Text('Rechazar'),
          ),
          FilledButton.tonal(
            onPressed: _busy ? null : () => _reviewRecovery(request, 'approved'),
            child: const Text('Aceptar'),
          ),
        ],
        if (status == 'failed' &&
            targetUid is String &&
            targetUid.isNotEmpty &&
            targetUid != widget.uid)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: _brick),
            onPressed: _busy ? null : () => _run(() => _suspendByUid(targetUid)),
            icon: const Icon(Icons.person_off_outlined, size: 18),
            label: const Text('Suspender cuenta'),
          ),
      ],
    );
  }

  Widget _recoveryTab(
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> recoverySnap,
  ) => Column(
    children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Row(
          children: [
            for (final entry in const {
              'all': 'Todas',
              'pending': 'Pendientes',
              'approved': 'Aceptadas',
              'verified': 'Verificadas',
              'failed': 'Fallidas',
              'rejected': 'Rechazadas',
            }.entries) ...[
              ChoiceChip(
                label: Text(entry.value),
                selected: _recoveryFilter == entry.key,
                onSelected: (_) =>
                    setState(() => _recoveryFilter = entry.key),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
      Expanded(
        child: _documentsFromSnapshot(
          recoverySnap,
          _recoveryCard,
          icon: Icons.lock_reset_outlined,
          emptyTitle: 'No hay solicitudes en este filtro',
          emptyMessage:
              'Las solicitudes enviadas desde Recuperar contraseña aparecerán aquí.',
          compare: (a, b) => _pendingFirst(a, b, 'creadoEn'),
          include: (doc) =>
              _recoveryFilter == 'all' ||
              doc.data()['estado'] == _recoveryFilter,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return StreamBuilder(
      stream: _recoveries,
      builder: (context, recoverySnap) => StreamBuilder(
        stream: _reports,
        builder: (context, reportSnap) => StreamBuilder(
          stream: _allListingsForCount,
          builder: (context, listingSnap) => StreamBuilder(
            stream: _users,
            builder: (context, userSnap) => StreamBuilder(
              stream: _listed,
              builder: (context, listedSnap) {
                final allListings = listingSnap.data?.docs ?? const [];
                final pendingAds = allListings
                    .where((d) => d.data()['estado'] == 'pending')
                    .length;
                final approvedAds = allListings
                    .where((d) => d.data()['estado'] == 'approved')
                    .length;
                final soldAds = allListings
                    .where((d) => d.data()['estado'] == 'sold')
                    .length;
                final pendingReps =
                    reportSnap.data?.docs
                        .where((d) => d.data()['estado'] == 'pending')
                        .length ??
                    0;
                final pendingRecs =
                    recoverySnap.data?.docs
                        .where(
                          (d) =>
                              d.data()['estado'] == 'pending' ||
                              d.data()['estado'] == 'failed',
                        )
                        .length ??
                    0;
                final totalNotifs = pendingAds + pendingReps + pendingRecs;
                final totalUsers = userSnap.data?.docs.length ?? 0;

                return LayoutBuilder(
                  builder: (context, rootConstraints) {
                    final wide = rootConstraints.maxWidth >= 560;
                    return Scaffold(
                      backgroundColor: Color.alphaBlend(
                        _indigo.withValues(alpha: .04),
                        scheme.surface,
                      ),
                      appBar: AppBar(
                        automaticallyImplyLeading: !widget.showAsHome,
                        title: widget.showAsHome
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [
                                          marketplaceEvergreen,
                                          marketplaceTeal,
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    child: const Icon(
                                      Icons.eco_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      wide
                                          ? 'ReUsa Cocha · SuperAdmin'
                                          : 'SuperAdmin',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              )
                            : const Text('SuperAdmin'),
                        backgroundColor: Colors.white,
                        actions: [
                          if (wide)
                            TextButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => showMarketplaceTerms(
                                      context,
                                      canEdit: true,
                                      uid: widget.uid,
                                    ),
                              icon: const Icon(Icons.policy_outlined),
                              label: const Text('Términos'),
                            )
                          else
                            IconButton(
                              onPressed: _busy
                                  ? null
                                  : () => showMarketplaceTerms(
                                      context,
                                      canEdit: true,
                                      uid: widget.uid,
                                    ),
                              icon: const Icon(Icons.policy_outlined),
                              tooltip: 'Términos y condiciones',
                            ),
                          IconButton(
                            onPressed: _busy ? null : _refresh,
                            icon: const Icon(Icons.refresh_rounded),
                            tooltip: 'Actualizar panel',
                          ),
                          if (wide && widget.showAsHome)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: TextButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () async {
                                        await maybeAuth?.signOut();
                                        if (context.mounted &&
                                            Navigator.of(context).canPop()) {
                                          Navigator.of(
                                            context,
                                          ).popUntil((route) => route.isFirst);
                                        }
                                      },
                                icon: const Icon(Icons.logout_rounded),
                                label: const Text('Cerrar sesión'),
                              ),
                            )
                          else
                            IconButton(
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      await maybeAuth?.signOut();
                                      if (context.mounted &&
                                          Navigator.of(context).canPop()) {
                                        Navigator.of(
                                          context,
                                        ).popUntil((route) => route.isFirst);
                                      }
                                    },
                              icon: const Icon(Icons.logout_rounded),
                              tooltip: 'Cerrar sesión',
                            ),
                        ],
                      ),
                      body: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1120),
                          child: LayoutBuilder(
                            builder: (context, constraints) => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (constraints.maxHeight >= 420)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      12,
                                      16,
                                      10,
                                    ),
                                    child: _AdminHeader(
                                      compact: constraints.maxHeight < 600,
                                      pendingAds: pendingAds,
                                      approvedAds: approvedAds,
                                      soldAds: soldAds,
                                      pendingReports: pendingReps,
                                      pendingRecoveries: pendingRecs,
                                      totalUsers: totalUsers,
                                      onTapPendingAds: () {
                                        _filterListings(ListingStatus.pending);
                                        _tabs.animateTo(1);
                                      },
                                      onTapApprovedAds: () {
                                        _filterListings(ListingStatus.approved);
                                        _tabs.animateTo(1);
                                      },
                                      onTapSoldAds: () {
                                        _filterListings(ListingStatus.sold);
                                        _tabs.animateTo(1);
                                      },
                                      onTapReports: () {
                                        setState(
                                          () => _reportStatusFilter = 'pending',
                                        );
                                        _tabs.animateTo(2);
                                      },
                                      onTapUsers: () => _tabs.animateTo(3),
                                      onTapRecoveries: () {
                                        setState(
                                          () => _recoveryFilter = 'pending',
                                        );
                                        _tabs.animateTo(4);
                                      },
                                    ),
                                  ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      border: Border.all(
                                        color: scheme.outlineVariant,
                                      ),
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: TabBar(
                                      controller: _tabs,
                                      labelColor: scheme.onPrimaryContainer,
                                      unselectedLabelColor: marketplaceInk,
                                      labelStyle: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                      unselectedLabelStyle: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      isScrollable: true,
                                      labelPadding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      dividerColor: Colors.transparent,
                                      indicatorSize: TabBarIndicatorSize.tab,
                                      indicatorPadding: const EdgeInsets.all(4),
                                      indicator: BoxDecoration(
                                        color: scheme.primaryContainer,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      tabs: [
                                        _badgeTab(
                                          'Notificaciones',
                                          Icons.notifications_active_outlined,
                                          totalNotifs,
                                        ),
                                        _badgeTab(
                                          'Anuncios',
                                          Icons.inventory_2_outlined,
                                          pendingAds,
                                        ),
                                        _badgeTab(
                                          'Reportes',
                                          Icons.flag_outlined,
                                          pendingReps,
                                        ),
                                        const Tab(
                                          text: 'Usuarios',
                                          icon: Icon(Icons.people_outline),
                                        ),
                                        _badgeTab(
                                          'Recuperación',
                                          Icons.lock_reset_outlined,
                                          pendingRecs,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (_busy) const LinearProgressIndicator(),
                                Expanded(
                                  child: TabBarView(
                                    controller: _tabs,
                                    children: [
                                      _notificationsTab(
                                        recoverySnap,
                                        reportSnap,
                                        listingSnap,
                                      ),
                                      _listingTab(listedSnap),
                                      _reportTab(reportSnap),
                                      _userTab(userSnap, allListings),
                                      _recoveryTab(recoverySnap),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Tab _badgeTab(String label, IconData icon, int count) => Tab(
    text: label,
    icon: Badge(
      isLabelVisible: count > 0,
      label: Text('$count'),
      child: Icon(icon),
    ),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    required this.color,
  });

  final String title;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          '$count',
          style: TextStyle(color: color, fontWeight: FontWeight.w800),
        ),
      ),
    ],
  );
}

class _AdminHeader extends StatelessWidget {
  const _AdminHeader({
    required this.compact,
    required this.pendingAds,
    required this.approvedAds,
    required this.soldAds,
    required this.pendingReports,
    required this.pendingRecoveries,
    required this.totalUsers,
    required this.onTapPendingAds,
    required this.onTapApprovedAds,
    required this.onTapSoldAds,
    required this.onTapReports,
    required this.onTapUsers,
    required this.onTapRecoveries,
  });

  final bool compact;
  final int pendingAds;
  final int approvedAds;
  final int soldAds;
  final int pendingReports;
  final int pendingRecoveries;
  final int totalUsers;
  final VoidCallback onTapPendingAds;
  final VoidCallback onTapApprovedAds;
  final VoidCallback onTapSoldAds;
  final VoidCallback onTapReports;
  final VoidCallback onTapUsers;
  final VoidCallback onTapRecoveries;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AnimatedEntrance(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [_forest, _teal, Color(0xFF3730A3)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -30,
                top: -40,
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: .08),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: compact ? 12 : 18,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .16),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.admin_panel_settings_outlined,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Centro de Control · SuperAdmin',
                                style: text.titleLarge?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (!compact)
                                const Text(
                                  'Toca cualquier indicador para ir directo a su sección.',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 14),
                      LayoutBuilder(
                        builder: (context, kpiConstraints) {
                          final pills = [
                            _KpiPill(
                              icon: Icons.schedule_rounded,
                              label: 'Por revisar: $pendingAds',
                              color: const Color(0xFFFDE68A),
                              onTap: onTapPendingAds,
                            ),
                            _KpiPill(
                              icon: Icons.check_circle_outline,
                              label: 'Publicados: $approvedAds',
                              color: const Color(0xFFA7F3D0),
                              onTap: onTapApprovedAds,
                            ),
                            _KpiPill(
                              icon: Icons.sell_outlined,
                              label: 'Vendidos: $soldAds',
                              color: const Color(0xFFDDD6FE),
                              onTap: onTapSoldAds,
                            ),
                            _KpiPill(
                              icon: Icons.flag_outlined,
                              label: 'Reportes: $pendingReports',
                              color: const Color(0xFFFECDD3),
                              onTap: onTapReports,
                            ),
                            _KpiPill(
                              icon: Icons.lock_reset_outlined,
                              label: 'Recuperación: $pendingRecoveries',
                              color: const Color(0xFFFED7AA),
                              onTap: onTapRecoveries,
                            ),
                            _KpiPill(
                              icon: Icons.people_outline,
                              label: 'Usuarios: $totalUsers',
                              color: const Color(0xFFBFDBFE),
                              onTap: onTapUsers,
                            ),
                          ];
                          if (kpiConstraints.maxWidth < 540) {
                            return SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final pill in pills) ...[
                                    pill,
                                    const SizedBox(width: 8),
                                  ],
                                ],
                              ),
                            );
                          }
                          return Wrap(spacing: 8, runSpacing: 8, children: pills);
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiPill extends StatelessWidget {
  const _KpiPill({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.black.withValues(alpha: .30),
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _AdminNotice extends StatelessWidget {
  const _AdminNotice({
    super.key,
    this.icon,
    required this.title,
    this.description,
    this.onRetry,
  });

  final IconData? icon;
  final String title;
  final String? description;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon case final glyph?)
              _AdminIcon(icon: glyph, color: _teal)
            else
              const CircularProgressIndicator(),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (description case final message?) ...[
              const SizedBox(height: 6),
              Text(message, textAlign: TextAlign.center),
            ],
            if (onRetry case final retry?) ...[
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: retry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Volver a intentar'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _AdminIcon extends StatelessWidget {
  const _AdminIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 48,
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: .16),
            color.withValues(alpha: .06),
          ],
        ),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(icon, color: color, size: 24),
    ),
  );
}

class _ListingThumbnail extends StatelessWidget {
  const _ListingThumbnail({required this.item, required this.color});

  final Listing item;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final photo = decodeListingPhoto(item.imageUrl);
    final placeholder = _AdminIcon(
      icon: Icons.inventory_2_outlined,
      color: color,
    );
    if (photo == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: Image.memory(
        photo,
        width: 50,
        height: 50,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }
}

class _AdminBadge extends StatelessWidget {
  const _AdminBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class _AdminEntry extends StatelessWidget {
  const _AdminEntry({
    required this.accentColor,
    required this.leading,
    required this.title,
    required this.badge,
    required this.details,
    required this.actions,
  });

  final Color accentColor;
  final Widget leading;
  final String title;
  final Widget badge;
  final List<String> details;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        leading,
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              badge,
              for (final detail in details.where((value) => value.isNotEmpty))
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    detail,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    final buttons = Wrap(spacing: 8, runSpacing: 4, children: actions);
    return HoverScaleCard(
      glowColor: accentColor,
      borderRadius: 18,
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: accentColor, width: 4)),
        ),
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 680) {
              return Row(
                children: [
                  Expanded(child: summary),
                  if (actions.isNotEmpty) const SizedBox(width: 16),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: buttons,
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                summary,
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  buttons,
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

@visibleForTesting
Future<({String status, String reason})?> showListingReviewDialogForTest(
  BuildContext context, {
  required Listing listing,
}) => showDialog<_Decision>(
  context: context,
  builder: (_) => _ListingReviewDialog(
    listing: listing,
    proof: const {},
    sellerProfile: null,
    canApprove: listing.status == ListingStatus.pending,
    canSuggestCorrections: true,
    canReject: true,
    sellerActive: true,
    canRemove: listing.status == ListingStatus.approved,
  ),
);

class _ListingReviewDialog extends StatefulWidget {
  const _ListingReviewDialog({
    required this.listing,
    required this.proof,
    required this.sellerProfile,
    required this.canApprove,
    required this.canSuggestCorrections,
    required this.canReject,
    required this.sellerActive,
    required this.canRemove,
    this.onSuspendSeller,
  });

  final Listing listing;
  final Map<String, dynamic> proof;
  final Map<String, dynamic>? sellerProfile;
  final bool canApprove;
  final bool canSuggestCorrections;
  final bool canReject;
  final bool sellerActive;
  final bool canRemove;
  final Future<void> Function()? onSuspendSeller;

  @override
  State<_ListingReviewDialog> createState() => _ListingReviewDialogState();
}

const _termsRejectionClauses = [
  (
    code: '1. Publicaciones y propiedad',
    reason:
        'El equipo no acredita propiedad del vendedor o el comprobante no es auténtico.',
  ),
  (
    code: '1. Descripción y fotografías',
    reason:
        'La foto, precio o descripción no corresponden al equipo real o faltan datos veraces.',
  ),
  (
    code: '2. Artículos y conductas prohibidas',
    reason:
        'Artículo robado, falsificado, ilegal, peligroso, engañoso o contenido prohibido.',
  ),
  (
    code: '3. Datos de verificación',
    reason:
        'Se exponen serie, IMEI o datos privados personales en la publicación pública.',
  ),
  (
    code: '5. Revisión y términos generales',
    reason:
        'Incumple los Términos y condiciones o no aplicó las correcciones solicitadas.',
  ),
];

class _ListingReviewDialogState extends State<_ListingReviewDialog> {
  final _reasonController = TextEditingController();
  bool _confirmed = false;

  static const _quickCorrections = [
    'Mejora la foto del comprobante para que sea legible.',
    'Aclara la descripción, marca, modelo o estado real del equipo.',
    'Actualiza la foto principal mostrando el equipo completo.',
    'Retira números de serie, IMEI o teléfonos del texto público.',
  ];

  String get _reason => _reasonController.text.trim();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  void _finish(ListingStatus status, [String? explicitReason]) {
    final raw = (explicitReason ?? _reason).trim();
    final safeReason = raw.length > 500 ? raw.substring(0, 500) : raw;
    Navigator.of(context).pop((
      status: status.name,
      reason: status == ListingStatus.approved ? '' : safeReason,
    ));
  }

  Future<void> _handleCorrections() async {
    if (_reason.isNotEmpty) {
      _finish(ListingStatus.correctionsRequested, _reason);
      return;
    }
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _CorrectionPromptDialog(
        listingTitle: widget.listing.title,
        suggestions: _quickCorrections,
        initialText: _reasonController.text,
      ),
    );
    if (!mounted || result == null || result.trim().isEmpty) return;
    _finish(ListingStatus.correctionsRequested, result);
  }

  Future<void> _handleTermsDecision(
    ListingStatus targetStatus, {
    required String title,
    required String confirmLabel,
  }) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _TermsReasonDialog(
        title: title,
        confirmLabel: confirmLabel,
        initialNote: _reasonController.text,
      ),
    );
    if (!mounted || result == null || result.trim().isEmpty) return;
    _finish(targetStatus, result);
  }

  @override
  Widget build(BuildContext context) {
    final listing = widget.listing;
    final photo = decodeListingPhoto(listing.imageUrl);
    final evidence = widget.proof['comprobante'];
    final proof = decodeListingPhoto(evidence, limit: maxProofBytes);
    final legacyProof =
        evidence is String &&
            evidence.trim().isNotEmpty &&
            !evidence.startsWith('data:')
        ? evidence
        : null;
    final labels = Theme.of(context).textTheme.titleSmall;
    final showDecisionBox =
        widget.canApprove ||
        widget.canSuggestCorrections ||
        widget.canReject ||
        widget.canRemove;
    final sellerName = [
      widget.sellerProfile?['nombres'],
      widget.sellerProfile?['apellidos'],
    ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' ');
    final sellerEmail = widget.sellerProfile?['email'];

    return AlertDialog(
      scrollable: true,
      title: Text(listing.title),
      content: SizedBox(
        width: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Chip(label: Text(listing.status?.label ?? 'Estado desconocido')),
                if (sellerName.isNotEmpty || sellerEmail is String)
                  Chip(
                    avatar: const Icon(Icons.person_outline, size: 16),
                    label: Text(
                      sellerName.isNotEmpty
                          ? '$sellerName (${sellerEmail ?? ''})'
                          : '$sellerEmail',
                    ),
                  ),
              ],
            ),
            if (listing.reviewReason case final reason?) ...[
              const SizedBox(height: 6),
              Text('Motivo anterior: $reason'),
            ],
            const SizedBox(height: 8),
            Text(listing.description),
            const SizedBox(height: 6),
            for (final value in [
              listing.category,
              listing.brand,
              listing.model,
              listing.condition,
              listing.location,
              listing.department,
            ])
              if (value != null && value.isNotEmpty) Text('· $value'),
            if (listing.priceInCents case final cents?)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Bs ${formatPrice(cents)}', style: labels),
              ),
            if (photo != null) ...[
              const SizedBox(height: 10),
              Image.memory(
                photo,
                height: 200,
                errorBuilder: (_, _, _) => const Text('Foto no disponible'),
              ),
            ],
            const SizedBox(height: 14),
            Text('Comprobante privado', style: labels),
            const SizedBox(height: 6),
            if (proof != null) ...[
              Image.memory(
                proof,
                height: 215,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    const Text('Comprobante no disponible'),
              ),
              TextButton.icon(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => Dialog.fullscreen(
                    child: Scaffold(
                      appBar: AppBar(
                        leading: IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close),
                          tooltip: 'Cerrar comprobante',
                        ),
                        title: const Text('Comprobante privado'),
                      ),
                      body: Center(
                        child: InteractiveViewer(
                          maxScale: 5,
                          child: Image.memory(
                            proof,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) =>
                                const Text('Comprobante no disponible'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                icon: const Icon(Icons.zoom_in_outlined),
                label: const Text('Ampliar comprobante'),
              ),
            ] else
              Text(legacyProof ?? 'Comprobante no disponible'),
            if (widget.proof['declaracionPropiedad'] == true)
              const Text('El vendedor declaró ser propietario.'),
            for (final field in {'serial': 'Serie', 'imei': 'IMEI'}.entries)
              if (widget.proof[field.key] case final String value
                  when value.isNotEmpty)
                SelectableText('${field.value} $value'),
            if (showDecisionBox) ...[
              const Divider(height: 24),
              Text('Sugerencias rápidas de corrección', style: labels),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final suggestion in _quickCorrections)
                    ActionChip(
                      label: Text(suggestion),
                      onPressed: () => setState(
                        () => _reasonController.text = suggestion,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _reasonController,
                decoration: const InputDecoration(
                  labelText: 'Indicación para el usuario (opcional aquí)',
                  helperText:
                      'Puedes escribir qué debe corregir aquí o pulsar Sugerir correcciones / Rechazar directamente.',
                  helperMaxLines: 2,
                ),
                maxLength: 500,
                maxLines: 3,
                onChanged: (_) => setState(() {}),
              ),
            ],
            if (widget.canRemove && listing.status == ListingStatus.reserved)
              const Text(
                'Al anular este anuncio se cancelará automáticamente la solicitud aceptada.',
              ),
            if (widget.canApprove) ...[
              if (!widget.sellerActive)
                const Text(
                  'Para aprobar, el vendedor debe tener una cuenta activa.',
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _confirmed,
                onChanged: (value) =>
                    setState(() => _confirmed = value ?? false),
                title: const Text(
                  'La foto y descripción cumplen los términos. El comprobante acredita la propiedad del equipo.',
                ),
              ),
            ],
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => showMarketplaceTerms(context),
                  child: const Text('Ver términos y condiciones'),
                ),
                if (widget.onSuspendSeller case final suspend?)
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: _brick),
                    onPressed: () async {
                      Navigator.of(context).pop();
                      await suspend();
                    },
                    child: Text(
                      widget.sellerActive
                          ? 'Suspender vendedor'
                          : 'Reactivar vendedor',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        if (widget.canSuggestCorrections)
          OutlinedButton.icon(
            onPressed: _handleCorrections,
            icon: const Icon(Icons.edit_note_rounded, size: 18),
            label: const Text('Sugerir correcciones'),
          ),
        if (widget.canReject)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: _brick),
            onPressed: () => _handleTermsDecision(
              ListingStatus.rejected,
              title: 'Rechazar según Términos y condiciones',
              confirmLabel: 'Confirmar rechazo',
            ),
            icon: const Icon(Icons.block_rounded, size: 18),
            label: const Text('Rechazar'),
          ),
        if (widget.canApprove)
          FilledButton(
            onPressed:
                _confirmed &&
                    widget.sellerActive &&
                    photo != null &&
                    (proof != null || legacyProof != null)
                ? () => _finish(ListingStatus.approved)
                : null,
            child: const Text('Aprobar'),
          ),
        if (widget.canRemove)
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _brick),
            onPressed: () => _reason.isNotEmpty
                ? _finish(ListingStatus.removed, _reason)
                : _handleTermsDecision(
                    ListingStatus.removed,
                    title: 'Anular según Términos y condiciones',
                    confirmLabel: 'Confirmar anulación',
                  ),
            child: const Text('Anular publicación'),
          ),
      ],
    );
  }
}

class _CorrectionPromptDialog extends StatefulWidget {
  const _CorrectionPromptDialog({
    required this.listingTitle,
    required this.suggestions,
    this.initialText = '',
  });

  final String listingTitle;
  final List<String> suggestions;
  final String initialText;

  @override
  State<_CorrectionPromptDialog> createState() =>
      _CorrectionPromptDialogState();
}

class _CorrectionPromptDialogState extends State<_CorrectionPromptDialog> {
  late final _controller = TextEditingController(text: widget.initialText);

  String get _text => _controller.text.trim();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Sugerir correcciones'),
    content: SizedBox(
      width: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Indica al usuario qué debe modificar en "${widget.listingTitle}". Esta observación llegará a su sección de Notificaciones.',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final item in widget.suggestions)
                ActionChip(
                  label: Text(item),
                  onPressed: () => setState(() => _controller.text = item),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: '¿Qué debe corregir en la publicación?',
              hintText:
                  'Ej. Mejora la foto del comprobante y corrige el modelo.',
            ),
            maxLength: 500,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      FilledButton.icon(
        onPressed: _text.isEmpty ? null : () => Navigator.of(context).pop(_text),
        icon: const Icon(Icons.send_rounded, size: 18),
        label: const Text('Enviar correcciones'),
      ),
    ],
  );
}

class _TermsReasonDialog extends StatefulWidget {
  const _TermsReasonDialog({
    required this.title,
    required this.confirmLabel,
    this.initialNote = '',
  });

  final String title;
  final String confirmLabel;
  final String initialNote;

  @override
  State<_TermsReasonDialog> createState() => _TermsReasonDialogState();
}

class _TermsReasonDialogState extends State<_TermsReasonDialog> {
  int? _selectedIndex;
  late final _noteController = TextEditingController(text: widget.initialNote);

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  String? get _combinedReason {
    final index = _selectedIndex;
    if (index == null) return null;
    final clause = _termsRejectionClauses[index];
    final extra = _noteController.text.trim();
    final full = extra.isEmpty
        ? 'Según Términos y condiciones (${clause.code}): ${clause.reason}'
        : 'Según Términos y condiciones (${clause.code}): ${clause.reason} Detalle: $extra';
    return full.length > 500 ? full.substring(0, 500) : full;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: SizedBox(
        width: 500,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Selecciona el motivo según los Términos y condiciones de ReUsa Cocha:',
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < _termsRejectionClauses.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: _selectedIndex == i
                      ? _brick.withValues(alpha: .08)
                      : colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() => _selectedIndex = i),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _selectedIndex == i
                              ? _brick
                              : colors.outlineVariant,
                          width: _selectedIndex == i ? 1.6 : 1,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            _selectedIndex == i
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            color: _selectedIndex == i
                                ? _brick
                                : colors.onSurfaceVariant,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _termsRejectionClauses[i].code,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _termsRejectionClauses[i].reason,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 6),
            TextField(
              controller: _noteController,
              decoration: const InputDecoration(
                labelText: 'Detalle adicional para el usuario (opcional)',
              ),
              maxLength: 200,
              maxLines: 2,
              onChanged: (_) => setState(() {}),
            ),
            TextButton(
              onPressed: () => showMarketplaceTerms(context),
              child: const Text('Ver Términos y condiciones completos'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _brick),
          onPressed: _combinedReason == null
              ? null
              : () => Navigator.of(context).pop(_combinedReason),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.description,
    required this.label,
    required this.choices,
    this.quickSuggestions = const [],
  });

  final String title;
  final String description;
  final String label;
  final Map<String, String> choices;
  final List<String> quickSuggestions;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();

  String get _reason => _controller.text.trim();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: SizedBox(
      width: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.description),
          if (widget.quickSuggestions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final item in widget.quickSuggestions)
                  ActionChip(
                    label: Text(item),
                    onPressed: () => setState(() => _controller.text = item),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: _controller,
            decoration: InputDecoration(labelText: widget.label),
            maxLength: 500,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      for (final choice in widget.choices.entries)
        FilledButton(
          onPressed: _reason.isEmpty
              ? null
              : () => Navigator.of(
                  context,
                ).pop((status: choice.key, reason: _reason)),
          child: Text(choice.value),
        ),
    ],
  );
}
