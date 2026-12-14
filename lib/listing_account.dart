import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'firebase_connection.dart';
import 'listing.dart';
import 'listing_photo.dart';
import 'marketplace_access.dart';
import 'marketplace_chat.dart';
import 'marketplace_purchases.dart';
import 'marketplace_terms.dart';
import 'marketplace_theme.dart';
import 'profile_settings_page.dart';
import 'submission_page.dart';
import 'superuser_page.dart';

String _accountSearchable(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll(RegExp('[úü]'), 'u');

class ListingAccount extends StatelessWidget {
  const ListingAccount({super.key, this.newListing = false});

  final bool newListing;

  @override
  Widget build(BuildContext context) => MarketplaceAccess(
    builder: (context, user, isSuperUser) => _AccountPage(
      key: ValueKey(user.uid),
      user: user,
      isSuperUser: isSuperUser,
      newListing: newListing,
    ),
  );
}

const _editableStatuses = {
  ListingStatus.pending,
  ListingStatus.correctionsRequested,
  ListingStatus.approved,
  ListingStatus.paused,
};

const _deletableStatuses = {
  ListingStatus.pending,
  ListingStatus.correctionsRequested,
  ListingStatus.approved,
  ListingStatus.paused,
  ListingStatus.rejected,
  ListingStatus.withdrawn,
};

enum _ListingFilter {
  all('Todos'),
  pending('Pendientes'),
  approved('Publicados'),
  paused('En pausa'),
  sold('Vendidos'),
  withdrawn('Retirados'),
  corrections('Por corregir');

  const _ListingFilter(this.label);

  final String label;

  bool includes(ListingStatus? status) => switch (this) {
    _ListingFilter.all => true,
    _ListingFilter.pending => status == ListingStatus.pending,
    _ListingFilter.approved => status == ListingStatus.approved,
    _ListingFilter.paused => status == ListingStatus.paused,
    _ListingFilter.sold => status == ListingStatus.sold,
    _ListingFilter.withdrawn =>
      status == ListingStatus.withdrawn || status == ListingStatus.removed,
    _ListingFilter.corrections => status == ListingStatus.correctionsRequested,
  };
}

typedef _AccountListing = ({
  QueryDocumentSnapshot<Map<String, dynamic>> doc,
  Listing listing,
});

Future<void> _saveUserListing(
  FirebaseFirestore db,
  String uid,
  DocumentReference<Map<String, dynamic>> ref,
  ListingDraft draft, {
  Map<String, dynamic>? previous,
}) async {
  final data = {
    ...draft.publicFields,
    'id': ref.id,
    'version': ((previous?['version'] as int?) ?? 0) + 1,
    'propietarioUid': uid,
    'estado': ListingStatus.pending.name,
    'actualizadoEn': FieldValue.serverTimestamp(),
  };
  final proof = {
    ...draft.privateFields,
    'propietarioUid': uid,
    'actualizadoEn': FieldValue.serverTimestamp(),
  };
  final proofRef = db.collection('revisionesPropiedad').doc(ref.id);
  if (previous == null) {
    final batch = db.batch();
    batch.set(ref, {...data, 'creadoEn': FieldValue.serverTimestamp()});
    batch.set(proofRef, proof);
    await batch.commit();
    return;
  }
  await db.runTransaction((transaction) async {
    await _checkCurrentUserListing(transaction, uid, ref, previous);
    transaction.update(ref, {
      ...data,
      'precio': FieldValue.delete(),
      'estadoEquipo': FieldValue.delete(),
      'motivoRevision': FieldValue.delete(),
      'revisadoEn': FieldValue.delete(),
      'revisadoPor': FieldValue.delete(),
      'creadoEn': previous['creadoEn'] ?? FieldValue.serverTimestamp(),
    });
    transaction.set(proofRef, proof);
  });
}

Future<void> _checkCurrentUserListing(
  Transaction transaction,
  String uid,
  DocumentReference<Map<String, dynamic>> ref,
  Map<String, dynamic> expected,
) async {
  final current = (await transaction.get(ref)).data();
  if (current == null ||
      current['propietarioUid'] != uid ||
      current['estado'] != expected['estado'] ||
      current['version'] != expected['version'] ||
      current['actualizadoEn'] != expected['actualizadoEn']) {
    throw FirebaseException(
      plugin: 'cloud_firestore',
      code: 'permission-denied',
    );
  }
}

class _AccountPage extends StatefulWidget {
  const _AccountPage({
    super.key,
    required this.user,
    required this.isSuperUser,
    required this.newListing,
  });

  final User user;
  final bool isSuperUser;
  final bool newListing;

  @override
  State<_AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<_AccountPage> {
  final _db = firestore;
  late final _listings = _db.collection('listings');
  late final _proofs = _db.collection('revisionesPropiedad');
  late final _newDocument = _listings.doc();
  late var _mine = _watchListings();
  _ListingFilter _filter = _ListingFilter.all;
  String _listingSearch = '';
  bool _busy = false;

  Stream<QuerySnapshot<Map<String, dynamic>>> _watchListings() => _listings
      .where('propietarioUid', isEqualTo: widget.user.uid)
      .snapshots(includeMetadataChanges: true);

  void _refreshListings() => setState(() => _mine = _watchListings());

  Future<void> _save(
    DocumentReference<Map<String, dynamic>> ref,
    ListingDraft draft, {
    Map<String, dynamic>? previous,
  }) => _saveUserListing(_db, widget.user.uid, ref, draft, previous: previous);

  Future<void> _checkCurrent(
    Transaction transaction,
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> expected,
  ) => _checkCurrentUserListing(transaction, widget.user.uid, ref, expected);

  Future<void> _edit(QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
      _run(() async {
        final proof = await _proofs
            .doc(doc.id)
            .get(const GetOptions(source: Source.server));
        if (!mounted) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => SubmissionPage(
              listing: doc.data(),
              proof: proof.data() ?? {},
              onSubmit: (draft) =>
                  _save(doc.reference, draft, previous: doc.data()),
            ),
          ),
        );
      });

  Future<void> _delete(QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
      _run(() async {
        final title = doc.data()['titulo'];
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Eliminar publicación'),
            content: Text(
              '¿Seguro que deseas eliminar "${title is String ? title : 'este anuncio'}" permanentemente? Esta acción no se puede deshacer.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: marketplaceCrimson,
                ),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Eliminar'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
        final batch = _db.batch();
        batch.delete(doc.reference);
        batch.delete(_proofs.doc(doc.id));
        await batch.commit();
        if (mounted) _showMessage('Publicación eliminada.');
      });

  Future<void> _withdraw(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) => _run(() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Retirar anuncio'),
        content: const Text(
          'El equipo dejará de aparecer en el catálogo y quedará en tu historial.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Retirar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _db.runTransaction((transaction) async {
      await _checkCurrent(transaction, doc.reference, doc.data());
      transaction.update(doc.reference, {
        'estado': ListingStatus.withdrawn.name,
        'actualizadoEn': FieldValue.serverTimestamp(),
      });
    });
    if (mounted) _showMessage('Anuncio retirado.');
  });

  Future<void> _togglePause(QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
      _run(() async {
        final wasPaused = doc.data()['estado'] == ListingStatus.paused.name;
        await _db.runTransaction((transaction) async {
          await _checkCurrent(transaction, doc.reference, doc.data());
          transaction.update(doc.reference, {
            'estado': wasPaused
                ? ListingStatus.approved.name
                : ListingStatus.paused.name,
            'actualizadoEn': FieldValue.serverTimestamp(),
          });
        });
        if (mounted) {
          _showMessage(
            wasPaused ? 'Anuncio reactivado.' : 'Anuncio puesto en pausa.',
          );
        }
      });

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on FirebaseException catch (error) {
      if (mounted) {
        _showMessage(
          error.code == 'permission-denied'
              ? 'El estado cambió o tu cuenta ya no puede realizar esta acción.'
              : 'No se pudo completar la operación. Revisa la conexión.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _openSuperuser() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MarketplaceAccess(
          builder: (context, user, isSuperUser) => isSuperUser
              ? SuperuserPage(uid: user.uid)
              : Scaffold(
                  appBar: AppBar(title: const Text('SuperUsuario')),
                  body: const MarketplaceNotice(
                    title: 'Esta cuenta no tiene acceso al panel',
                    icon: Icons.lock_outline,
                  ),
                ),
        ),
      ),
    );
  }

  void _openSubmission() => Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => const ListingAccount(newListing: true)),
  );

  void _openPurchases() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MarketplaceAccess(
        builder: (_, user, _) => PurchaseRequestsPage(uid: user.uid),
      ),
    ),
  );

  void _openMessages() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MarketplaceAccess(
        builder: (_, user, _) => MarketplaceConversationsPage(uid: user.uid),
      ),
    ),
  );

  void _openNotifications() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MarketplaceAccess(
        builder: (_, user, _) => UserNotificationsPage(uid: user.uid),
      ),
    ),
  );

  void _openProfile() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MarketplaceAccess(
        builder: (_, user, _) =>
            ProfileSettingsPage(uid: user.uid, email: user.email ?? ''),
      ),
    ),
  );

  void _showListing(Listing listing) {
    showDialog<void>(
      context: context,
      builder: (context) {
        final photo = decodeListingPhoto(listing.imageUrl);
        final metadata = [
          ?listing.category,
          ?listing.brand,
          ?listing.model,
          ?listing.condition,
          ?listing.location,
          ?listing.department,
        ];
        return AlertDialog(
          scrollable: true,
          title: Text(listing.title),
          content: SizedBox(
            width: 480,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (photo != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.memory(
                      photo,
                      width: double.infinity,
                      height: 230,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _StatusPill(status: listing.status),
                const SizedBox(height: 10),
                if (listing.priceInCents case final price?)
                  Text(
                    'Bs ${formatPrice(price)}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: marketplaceTeal,
                    ),
                  ),
                if (metadata.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(metadata.join(' · ')),
                ],
                if (listing.description.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(listing.description),
                ],
                if (listing.reviewReason case final reason?) ...[
                  const Divider(height: 24),
                  Text(
                    'Motivo de revisión',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(reason),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _cardActions(_AccountListing item) {
    final status = item.listing.status;
    final disabled = _busy || item.doc.metadata.hasPendingWrites;
    return [
      TextButton.icon(
        onPressed: () => _showListing(item.listing),
        icon: const Icon(Icons.visibility_outlined, size: 17),
        label: const Text('Ver detalle'),
      ),
      if (!widget.isSuperUser && _editableStatuses.contains(status))
        TextButton.icon(
          onPressed: disabled ? null : () => _edit(item.doc),
          icon: const Icon(Icons.edit_outlined, size: 17),
          label: Text(
            status == ListingStatus.correctionsRequested
                ? 'Corregir'
                : 'Editar',
          ),
        ),
      if (!widget.isSuperUser &&
          (status == ListingStatus.approved || status == ListingStatus.paused))
        TextButton.icon(
          onPressed: disabled ? null : () => _togglePause(item.doc),
          icon: Icon(
            status == ListingStatus.paused
                ? Icons.play_circle_outline
                : Icons.pause_circle_outline,
            size: 17,
          ),
          label: Text(
            status == ListingStatus.paused ? 'Reactivar' : 'Pausar',
          ),
        ),
      if (!widget.isSuperUser && _deletableStatuses.contains(status))
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: marketplaceCrimson),
          onPressed: disabled ? null : () => _delete(item.doc),
          icon: const Icon(Icons.delete_outline, size: 17),
          label: const Text('Eliminar'),
        ),
    ];
  }

  PopupMenuButton<String>? _listingMenu(_AccountListing item) {
    final status = item.listing.status;
    if (widget.isSuperUser ||
        (!_editableStatuses.contains(status) &&
            !_deletableStatuses.contains(status))) {
      return null;
    }
    return PopupMenuButton<String>(
      enabled: !_busy && !item.doc.metadata.hasPendingWrites,
      tooltip: 'Más acciones',
      onSelected: (action) {
        if (action == 'edit') _edit(item.doc);
        if (action == 'pause') _togglePause(item.doc);
        if (action == 'withdraw') _withdraw(item.doc);
        if (action == 'delete') _delete(item.doc);
      },
      itemBuilder: (_) => [
        if (_editableStatuses.contains(status))
          PopupMenuItem(
            value: 'edit',
            child: Text(
              status == ListingStatus.correctionsRequested
                  ? 'Corregir'
                  : 'Editar',
            ),
          ),
        if (status == ListingStatus.approved || status == ListingStatus.paused)
          PopupMenuItem(
            value: 'pause',
            child: Text(
              status == ListingStatus.paused ? 'Reactivar' : 'Poner en pausa',
            ),
          ),
        if (status == ListingStatus.approved || status == ListingStatus.paused)
          const PopupMenuItem(
            value: 'withdraw',
            child: Text('Retirar del catálogo'),
          ),
        if (_deletableStatuses.contains(status))
          const PopupMenuItem(
            value: 'delete',
            child: Text(
              'Eliminar publicación',
              style: TextStyle(color: marketplaceCrimson),
            ),
          ),
      ],
    );
  }

  List<Widget> _shortcuts(int notificationAlerts) => [
    if (widget.isSuperUser)
      _AccountShortcut(
        title: 'Panel de SuperAdmin',
        subtitle: 'Notificaciones, anuncios, reportes, usuarios y términos',
        icon: Icons.admin_panel_settings_outlined,
        color: marketplaceIndigo,
        onTap: _busy ? null : _openSuperuser,
      ),
    if (!widget.isSuperUser) ...[
      _AccountShortcut(
        title: 'Notificaciones',
        subtitle: notificationAlerts > 0
            ? '$notificationAlerts aviso${notificationAlerts == 1 ? '' : 's'} de revisión o corrección'
            : 'Correcciones solicitadas, rechazos y aprobaciones',
        icon: Icons.notifications_active_outlined,
        color: notificationAlerts > 0 ? marketplaceCrimson : marketplaceAmber,
        badgeCount: notificationAlerts,
        onTap: _busy ? null : _openNotifications,
      ),
      _AccountShortcut(
        title: 'Publicar equipo',
        subtitle: 'Envía un anuncio a revisión',
        icon: Icons.add_box_outlined,
        color: marketplaceTeal,
        onTap: _busy ? null : _openSubmission,
      ),
      _AccountShortcut(
        title: 'Solicitudes de compra',
        subtitle: 'Enviadas y recibidas',
        icon: Icons.shopping_bag_outlined,
        color: const Color(0xFF2563EB),
        onTap: _busy ? null : _openPurchases,
      ),
      _AccountShortcut(
        title: 'Mensajes',
        subtitle: 'Conversaciones con compradores y vendedores',
        icon: Icons.chat_bubble_outline,
        color: marketplaceIndigo,
        onTap: _busy ? null : _openMessages,
      ),
    ],
    _AccountShortcut(
      title: 'Mi perfil y ubicación',
      subtitle: 'Ubicación en Maps, rango, contraseña y sesión',
      icon: Icons.manage_accounts_outlined,
      color: marketplaceAmber,
      onTap: _busy ? null : _openProfile,
    ),
    _AccountShortcut(
      title: 'Términos y condiciones',
      subtitle: widget.isSuperUser
          ? 'Consulta y edita las reglas del marketplace'
          : 'Consulta las reglas de ReUsa Cocha',
      icon: Icons.policy_outlined,
      color: marketplaceViolet,
      onTap: () => showMarketplaceTerms(
        context,
        canEdit: widget.isSuperUser,
        uid: widget.user.uid,
      ),
    ),
  ];

  Widget _accountDashboard(
    BuildContext context,
    AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot,
  ) {
    final docs = snapshot.data?.docs;
    final items =
        [
          if (docs != null)
            for (final doc in docs)
              (doc: doc, listing: Listing(doc.id, doc.data())),
        ]..sort(
          (a, b) => (b.listing.updatedAt?.millisecondsSinceEpoch ?? 0)
              .compareTo(a.listing.updatedAt?.millisecondsSinceEpoch ?? 0),
        );
    final pendingCorrections = items
        .where(
          (item) => item.listing.status == ListingStatus.correctionsRequested,
        )
        .toList();
    final notificationAlerts = items
        .where(
          (item) =>
              item.listing.status == ListingStatus.correctionsRequested ||
              item.listing.status == ListingStatus.rejected ||
              item.listing.status == ListingStatus.removed,
        )
        .length;
    final visible = items
        .where((item) => _filter.includes(item.listing.status))
        .where((item) {
          if (_listingSearch.isEmpty) return true;
          return _accountSearchable([
            item.listing.title,
            item.listing.description,
            ?item.listing.brand,
            ?item.listing.model,
            ?item.listing.category,
          ].join(' ')).contains(_accountSearchable(_listingSearch));
        })
        .toList();
    final isCached = snapshot.data?.metadata.isFromCache == true;
    final textTheme = Theme.of(context).textTheme;
    Widget? status;
    if (snapshot.hasError) {
      final error = snapshot.error;
      status = MarketplaceNotice(
        key: const ValueKey('error'),
        icon: Icons.sync_problem_outlined,
        title: 'No se pudieron cargar tus anuncios',
        description:
            error is FirebaseException && error.code == 'permission-denied'
            ? 'Firebase rechazó la consulta de esta cuenta.'
            : 'Comprueba tu conexión e intenta nuevamente.',
        actions: [
          OutlinedButton(
            onPressed: _refreshListings,
            child: const Text('Reintentar'),
          ),
        ],
      );
    } else if (docs == null || (isCached && items.isEmpty)) {
      status = MarketplaceNotice(
        key: const ValueKey('loading'),
        icon: Icons.sync_outlined,
        title: 'Buscando tus anuncios',
        description:
            'Puedes usar los accesos de tu cuenta mientras se actualizan.',
        actions: [
          OutlinedButton(
            onPressed: _refreshListings,
            child: const Text('Actualizar'),
          ),
        ],
      );
    } else if (items.isEmpty) {
      status = MarketplaceNotice(
        key: const ValueKey('empty'),
        icon: Icons.inventory_2_outlined,
        title: 'Todavía no tienes anuncios',
        description:
            'Cuando publiques un equipo, podrás seguir su revisión aquí.',
        actions: [
          if (!widget.isSuperUser)
            FilledButton.tonalIcon(
              onPressed: _busy ? null : _openSubmission,
              icon: const Icon(Icons.add),
              label: const Text('Crear primer anuncio'),
            ),
        ],
      );
    } else if (visible.isEmpty) {
      status = MarketplaceNotice(
        key: const ValueKey('filtered'),
        icon: Icons.filter_list_off,
        title: 'Ninguna publicación coincide',
        description: 'Cambia el filtro o el texto del buscador.',
        actions: [
          TextButton(
            onPressed: () => setState(() {
              _filter = _ListingFilter.all;
              _listingSearch = '';
            }),
            child: const Text('Ver todos'),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontal = constraints.maxWidth >= 680 ? 28.0 : 16.0;
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(horizontal, 16, horizontal, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _AccountHero(
                      email: widget.user.email,
                      isSuperUser: widget.isSuperUser,
                    ),
                    const SizedBox(height: 22),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 620 ? 2 : 1;
                        const gap = 10.0;
                        final width =
                            (constraints.maxWidth - (columns - 1) * gap) /
                            columns;
                        return Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: [
                            for (final shortcut
                                in _shortcuts(notificationAlerts))
                              SizedBox(width: width, child: shortcut),
                          ],
                        );
                      },
                    ),
                    if (!widget.isSuperUser && pendingCorrections.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: marketplaceAmber.withValues(alpha: .10),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: marketplaceAmber.withValues(alpha: .45),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.edit_notifications_outlined,
                                  color: Color(0xFFB45309),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Correcciones solicitadas (${pendingCorrections.length})',
                                    style: textTheme.titleSmall?.copyWith(
                                      color: const Color(0xFF92400E),
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: _openNotifications,
                                  child: const Text('Ver todas'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            for (final item in pendingCorrections)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${item.listing.title}: ${item.listing.reviewReason ?? 'Revisa las observaciones del SuperUsuario.'}',
                                        style: const TextStyle(
                                          color: Color(0xFF78350F),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    FilledButton.tonal(
                                      onPressed: _busy
                                          ? null
                                          : () => _edit(item.doc),
                                      child: const Text('Corregir'),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 26),
                    if (!widget.isSuperUser) ...[
                      Text(
                        'Mis publicaciones',
                        style: textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (items.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final filter in _ListingFilter.values)
                              ChoiceChip(
                                label: Text(
                                  '${filter.label} · ${items.where((item) => filter.includes(item.listing.status)).length}',
                                ),
                                selected: _filter == filter,
                                onSelected: (_) =>
                                    setState(() => _filter = filter),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          decoration: const InputDecoration(
                            labelText: 'Buscar en mis publicaciones',
                            prefixIcon: Icon(Icons.search),
                          ),
                          onChanged: (value) =>
                              setState(() => _listingSearch = value),
                        ),
                      ],
                      if (isCached && items.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Mostrando la última copia disponible.',
                          style: textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
            ),
            if (!widget.isSuperUser)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(horizontal, 0, horizontal, 24),
                sliver: status != null
                    ? SliverToBoxAdapter(
                        child: AnimatedSwitcher(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 220),
                          child: status,
                        ),
                      )
                    : SliverList.builder(
                        itemCount: visible.length,
                        itemBuilder: (context, index) {
                          final item = visible[index];
                          return AnimatedEntrance(
                            index: index,
                            child: _AccountListingTile(
                              key: ValueKey(item.listing.id),
                              listing: item.listing,
                              onTap: () => _showListing(item.listing),
                              actions: _cardActions(item),
                              menu: _listingMenu(item),
                            ),
                          );
                        },
                      ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.newListing) {
      if (widget.isSuperUser) {
        return Scaffold(
          appBar: AppBar(title: const Text('Publicaciones')),
          body: const MarketplaceNotice(
            title: 'El SuperUsuario no puede publicar anuncios',
            description:
                'Esta cuenta se usa para revisar publicaciones, reportes y usuarios.',
            icon: Icons.admin_panel_settings_outlined,
          ),
        );
      }
      return SubmissionPage(onSubmit: (draft) => _save(_newDocument, draft));
    }
    if (widget.isSuperUser) {
      return SuperuserPage(uid: widget.user.uid);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi cuenta'),
        actions: [
          IconButton(
            tooltip: 'Mi perfil',
            onPressed: _busy ? null : _openProfile,
            icon: const Icon(Icons.person_outline),
          ),
          IconButton(
            tooltip: 'Cerrar sesión',
            onPressed: _busy ? null : () => _run(auth.signOut),
            icon: const Icon(Icons.logout),
          ),
        ],
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(minHeight: 3),
              )
            : null,
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1024),
            child: StreamBuilder(stream: _mine, builder: _accountDashboard),
          ),
        ),
      ),
    );
  }
}

class _AccountHero extends StatelessWidget {
  const _AccountHero({required this.email, required this.isSuperUser});

  final String? email;
  final bool isSuperUser;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return TweenAnimationBuilder<double>(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      tween: Tween(begin: 0.0, end: 1.0),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 9),
          child: child,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [marketplaceEvergreen, marketplaceTeal],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Stack(
            children: [
              PositionedDirectional(
                end: -34,
                top: -44,
                child: SizedBox(
                  width: 168,
                  height: 168,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: .09),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(22),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 27,
                      backgroundColor: const Color(0xFFFDE68A),
                      foregroundColor: marketplaceInk,
                      child: Icon(
                        isSuperUser
                            ? Icons.admin_panel_settings_outlined
                            : Icons.person_outline,
                        size: 29,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isSuperUser ? 'SuperUsuario' : 'Mi Cuenta',
                            style: theme.headlineSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (email case final address? when address.isNotEmpty)
                            Text(
                              address,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.bodyMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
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

class _AccountShortcut extends StatelessWidget {
  const _AccountShortcut({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
    this.badgeCount = 0,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) => HoverScaleCard(
    glowColor: color,
    onTap: onTap,
    borderRadius: 18,
    child: ListTile(
      minVerticalPadding: 14,
      leading: Badge(
        isLabelVisible: badgeCount > 0,
        label: Text('$badgeCount'),
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                color.withValues(alpha: .16),
                color.withValues(alpha: .06),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, size: 23, color: color),
        ),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle),
      trailing: Icon(Icons.chevron_right_rounded, color: color),
    ),
  );
}

class _AccountListingTile extends StatelessWidget {
  const _AccountListingTile({
    super.key,
    required this.listing,
    required this.onTap,
    this.actions = const [],
    this.menu,
  });

  final Listing listing;
  final VoidCallback onTap;
  final List<Widget> actions;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final photo = decodeListingPhoto(listing.imageUrl);
    final metadata = [
      if (listing.priceInCents case final price?) 'Bs ${formatPrice(price)}',
      ?listing.category,
    ];
    final placeholder = ColoredBox(
      color: colors.primaryContainer,
      child: Icon(Icons.inventory_2_outlined, color: colors.onPrimaryContainer),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox.square(
                      dimension: 58,
                      child: photo == null
                          ? placeholder
                          : Image.memory(
                              photo,
                              fit: BoxFit.cover,
                              cacheWidth: 156,
                              errorBuilder: (_, _, _) => placeholder,
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          listing.title,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (metadata.isNotEmpty) Text(metadata.join(' · ')),
                        const SizedBox(height: 5),
                        _StatusPill(status: listing.status),
                        if (listing.reviewReason case final reason?) ...[
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color:
                                  listing.status ==
                                      ListingStatus.correctionsRequested
                                  ? marketplaceAmber.withValues(alpha: .12)
                                  : colors.errorContainer.withValues(
                                      alpha: .45,
                                    ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              listing.status ==
                                      ListingStatus.correctionsRequested
                                  ? 'Corrección solicitada: $reason'
                                  : 'Motivo de revisión: $reason',
                              style: TextStyle(
                                color:
                                    listing.status ==
                                        ListingStatus.correctionsRequested
                                    ? const Color(0xFF92400E)
                                    : colors.error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (menu case final moreMenu?)
                    moreMenu
                  else
                    const SizedBox(width: 9),
                ],
              ),
              if (actions.isNotEmpty) ...[
                const Divider(height: 16),
                Wrap(spacing: 4, runSpacing: 2, children: actions),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final ListingStatus? status;

  @override
  Widget build(BuildContext context) {
    final (icon, foreground) = switch (status) {
      ListingStatus.approved => (
        Icons.check_circle_outline,
        const Color(0xFF146245),
      ),
      ListingStatus.pending => (Icons.schedule, const Color(0xFF85531A)),
      ListingStatus.correctionsRequested => (
        Icons.edit_note,
        const Color(0xFFA04F1E),
      ),
      ListingStatus.rejected || ListingStatus.removed => (
        Icons.remove_circle_outline,
        const Color(0xFFA83940),
      ),
      ListingStatus.reserved => (
        Icons.event_available,
        const Color(0xFF2B4F88),
      ),
      ListingStatus.paused => (
        Icons.pause_circle_outline,
        const Color(0xFF6B7280),
      ),
      ListingStatus.sold => (Icons.task_alt, const Color(0xFF5C4B83)),
      _ => (Icons.info_outline, const Color(0xFF465953)),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 5,
          children: [
            Icon(icon, size: 14, color: foreground),
            Text(
              status?.label ?? 'Estado desconocido',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class UserNotificationsPage extends StatefulWidget {
  const UserNotificationsPage({super.key, required this.uid});

  final String uid;

  @override
  State<UserNotificationsPage> createState() => _UserNotificationsPageState();
}

class _UserNotificationsPageState extends State<UserNotificationsPage> {
  final FirebaseFirestore? _db = maybeFirestore;
  String _filter = 'all';
  bool _busy = false;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _stream = _watch();

  Stream<QuerySnapshot<Map<String, dynamic>>> _watch() {
    final db = _db;
    if (db == null) return const Stream.empty();
    return db
        .collection('listings')
        .where('propietarioUid', isEqualTo: widget.uid)
        .snapshots(includeMetadataChanges: true);
  }

  void _refresh() => setState(() => _stream = _watch());

  Future<void> _editCorrection(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final db = _db;
    if (_busy || db == null) return;
    setState(() => _busy = true);
    try {
      final proof = await db
          .collection('revisionesPropiedad')
          .doc(doc.id)
          .get(const GetOptions(source: Source.server));
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => SubmissionPage(
            listing: doc.data(),
            proof: proof.data() ?? {},
            onSubmit: (draft) => _saveUserListing(
              db,
              widget.uid,
              doc.reference,
              draft,
              previous: doc.data(),
            ),
          ),
        ),
      );
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.message ?? 'No se pudo abrir el editor de la publicación.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteListing(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final db = _db;
    if (_busy || db == null) return;
    final title = doc.data()['titulo'];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar publicación'),
        content: Text(
          '¿Deseas eliminar "${title is String ? title : 'este anuncio'}" permanentemente?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: marketplaceCrimson),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final batch = db.batch();
      batch.delete(doc.reference);
      batch.delete(db.collection('revisionesPropiedad').doc(doc.id));
      await batch.commit();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Publicación eliminada.')));
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.message ?? 'No se pudo eliminar la publicación.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Notificaciones'),
      actions: [
        IconButton(
          onPressed: _busy ? null : _refresh,
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'Actualizar notificaciones',
        ),
      ],
      bottom: _busy
          ? const PreferredSize(
              preferredSize: Size.fromHeight(3),
              child: LinearProgressIndicator(minHeight: 3),
            )
          : null,
    ),
    body: Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Row(
            children: [
              for (final entry in const {
                'all': 'Todas',
                'corrections': 'Por corregir',
                'rejected': 'Rechazadas / Anuladas',
                'approved': 'Aprobadas',
              }.entries) ...[
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _filter == entry.key,
                  onSelected: (_) => setState(() => _filter = entry.key),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        Expanded(
          child: _db == null
              ? const MarketplaceNotice(
                  icon: Icons.notifications_none_rounded,
                  title: 'No tienes notificaciones',
                  description:
                      'Aquí verás correcciones solicitadas, rechazos y aprobaciones de tus publicaciones.',
                )
              : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _stream,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return MarketplaceNotice(
                        icon: Icons.cloud_off_outlined,
                        title: 'No se pudieron cargar las notificaciones',
                        actions: [
                          OutlinedButton(
                            onPressed: _refresh,
                            child: const Text('Reintentar'),
                          ),
                        ],
                      );
                    }
                    if (!snapshot.hasData) {
                      return const MarketplaceNotice(
                        icon: Icons.sync_outlined,
                        title: 'Cargando notificaciones',
                      );
                    }
                    final items = [
                      for (final doc in snapshot.data!.docs)
                        (doc: doc, listing: Listing(doc.id, doc.data())),
                    ].where((item) {
                      final st = item.listing.status;
                      final isRelevant =
                          st == ListingStatus.correctionsRequested ||
                          st == ListingStatus.rejected ||
                          st == ListingStatus.removed ||
                          st == ListingStatus.approved;
                      if (!isRelevant) return false;
                      return switch (_filter) {
                        'corrections' => st == ListingStatus.correctionsRequested,
                        'rejected' =>
                          st == ListingStatus.rejected ||
                          st == ListingStatus.removed,
                        'approved' => st == ListingStatus.approved,
                        _ => true,
                      };
                    }).toList()
                      ..sort((a, b) {
                        int priority(ListingStatus? s) => switch (s) {
                          ListingStatus.correctionsRequested => 0,
                          ListingStatus.rejected || ListingStatus.removed => 1,
                          ListingStatus.approved => 2,
                          _ => 3,
                        };
                        final p = priority(
                          a.listing.status,
                        ).compareTo(priority(b.listing.status));
                        if (p != 0) return p;
                        final tb =
                            (b.listing.reviewedAt ?? b.listing.updatedAt)
                                ?.millisecondsSinceEpoch ??
                            0;
                        final ta =
                            (a.listing.reviewedAt ?? a.listing.updatedAt)
                                ?.millisecondsSinceEpoch ??
                            0;
                        return tb.compareTo(ta);
                      });

                    if (items.isEmpty) {
                      return const MarketplaceNotice(
                        icon: Icons.notifications_none_rounded,
                        title: 'No hay notificaciones en este filtro',
                        description:
                            'Cuando el SuperUsuario revise tus publicaciones, sus observaciones aparecerán aquí.',
                      );
                    }

                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            final listing = item.listing;
                            final st = listing.status;
                            final isCorrection =
                                st == ListingStatus.correctionsRequested;
                            final isNegative =
                                st == ListingStatus.rejected ||
                                st == ListingStatus.removed;
                            final accent = isCorrection
                                ? marketplaceAmber
                                : isNegative
                                ? marketplaceCrimson
                                : marketplaceTeal;
                            final heading = switch (st) {
                              ListingStatus.correctionsRequested =>
                                'Corrección solicitada en tu publicación',
                              ListingStatus.rejected =>
                                'Publicación rechazada por Términos',
                              ListingStatus.removed =>
                                'Publicación anulada por SuperUsuario',
                              ListingStatus.approved => 'Publicación aprobada',
                              _ => 'Actualización de publicación',
                            };
                            final photo = decodeListingPhoto(listing.imageUrl);
                            return AnimatedEntrance(
                              index: index,
                              child: Card(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                  side: BorderSide(
                                    color: accent.withValues(alpha: .4),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          if (photo != null)
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              child: Image.memory(
                                                photo,
                                                width: 48,
                                                height: 48,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, _, _) =>
                                                    const SizedBox.shrink(),
                                              ),
                                            )
                                          else
                                            Icon(
                                              isCorrection
                                                  ? Icons.edit_note_rounded
                                                  : isNegative
                                                  ? Icons.block_rounded
                                                  : Icons.check_circle_outline,
                                              color: accent,
                                              size: 32,
                                            ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  heading,
                                                  style: TextStyle(
                                                    color: accent,
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 13,
                                                  ),
                                                ),
                                                Text(
                                                  listing.title,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          _StatusPill(status: st),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: accent.withValues(alpha: .08),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Text(
                                          isCorrection
                                              ? 'Qué debes modificar: ${listing.reviewReason ?? 'Revisa tu publicación y vuelve a enviarla.'}'
                                              : isNegative
                                              ? (listing.reviewReason ??
                                                    'Incumple los Términos y condiciones de la aplicación.')
                                              : 'Tu equipo fue aprobado y ya está visible en el catálogo.',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: isNegative
                                                ? marketplaceCrimson
                                                : null,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          if (isCorrection)
                                            FilledButton.icon(
                                              onPressed: _busy
                                                  ? null
                                                  : () => _editCorrection(
                                                      item.doc,
                                                    ),
                                              icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 18,
                                              ),
                                              label: const Text(
                                                'Corregir publicación',
                                              ),
                                            ),
                                          if (isNegative) ...[
                                            OutlinedButton.icon(
                                              onPressed: () =>
                                                  showMarketplaceTerms(context),
                                              icon: const Icon(
                                                Icons.policy_outlined,
                                                size: 18,
                                              ),
                                              label: const Text('Ver términos'),
                                            ),
                                            if (st == ListingStatus.rejected)
                                              TextButton.icon(
                                                style: TextButton.styleFrom(
                                                  foregroundColor:
                                                      marketplaceCrimson,
                                                ),
                                                onPressed: _busy
                                                    ? null
                                                    : () => _deleteListing(
                                                        item.doc,
                                                      ),
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                  size: 18,
                                                ),
                                                label: const Text('Eliminar'),
                                              ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    ),
  );
}
