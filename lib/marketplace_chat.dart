import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'firebase_connection.dart';
import 'listing.dart';
import 'listing_photo.dart';
import 'listing_report_page.dart';
import 'marketplace_theme.dart';

class MarketplaceChatPage extends StatefulWidget {
  const MarketplaceChatPage({
    super.key,
    required this.uid,
    required this.listing,
    this.buyerUid,
  });

  final String uid;
  final Listing listing;
  final String? buyerUid;

  @override
  State<MarketplaceChatPage> createState() => _MarketplaceChatPageState();
}

class _MarketplaceChatPageState extends State<MarketplaceChatPage> {
  final _message = TextEditingController();
  late final _buyerUid = widget.buyerUid ?? widget.uid;
  late final _conversationId = '${widget.listing.id}_$_buyerUid';
  late final _conversation = firestore
      .collection('conversaciones')
      .doc(_conversationId);
  late final _listingRef = firestore
      .collection('listings')
      .doc(widget.listing.id);
  bool _sending = false;
  bool _markingSold = false;
  String? _error;

  bool get _isSeller => widget.uid == widget.listing.sellerId;

  String? get _otherParticipantUid =>
      _isSeller ? _buyerUid : widget.listing.sellerId;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  String _safeTitle(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Equipo';
    return trimmed.length > 100 ? trimmed.substring(0, 100) : trimmed;
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    final sellerUid = widget.listing.sellerId;
    if (_sending || text.isEmpty || sellerUid == null) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await firestore.runTransaction((transaction) async {
        final conversation = await transaction.get(_conversation);
        if (!conversation.exists) {
          if (_isSeller) {
            throw StateError('La conversación todavía no existe.');
          }
          final listing = (await transaction.get(_listingRef)).data();
          if (listing == null ||
              listing['estado'] != ListingStatus.approved.name ||
              listing['propietarioUid'] != sellerUid) {
            throw StateError(
              'El anuncio ya no está disponible para conversación.',
            );
          }
          transaction.set(_conversation, {
            'anuncioId': widget.listing.id,
            'compradorUid': widget.uid,
            'vendedorUid': sellerUid,
            'participantes': [widget.uid, sellerUid],
            'tituloAnuncio': _safeTitle(widget.listing.title),
            'creadoEn': FieldValue.serverTimestamp(),
          });
        } else {
          transaction.update(_conversation, {
            'ultimoMensaje': text,
            'actualizadoEn': FieldValue.serverTimestamp(),
          });
        }
        final msgRef = _conversation.collection('mensajes').doc();
        transaction.set(msgRef, {
          'emisorUid': widget.uid,
          'texto': text,
          'creadoEn': FieldValue.serverTimestamp(),
        });
      });
      _message.clear();
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(
          () => _error = error.code == 'permission-denied'
              ? 'Firebase no autorizó enviar este mensaje. Verifica que las reglas de Firestore estén actualizadas y que tu cuenta esté activa.'
              : 'No se pudo enviar el mensaje (${error.code}). Revisa tu conexión.',
        );
      }
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _markSold() async {
    if (!_isSeller || _markingSold) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Marcar como vendido'),
        content: const Text(
          'El producto aparecerá marcado como "Vendido" en el catálogo de Inicio y se cerrará la venta.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.sell_outlined),
            label: const Text('Confirmar vendido'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _markingSold = true;
      _error = null;
    });
    try {
      await firestore.runTransaction((transaction) async {
        final current = (await transaction.get(_listingRef)).data();
        final currentStatus = current?['estado'];
        if (current == null ||
            current['propietarioUid'] != widget.uid ||
            (currentStatus != ListingStatus.approved.name &&
                currentStatus != ListingStatus.paused.name)) {
          throw StateError('Este anuncio ya cambió de estado.');
        }
        transaction.update(_listingRef, {
          'estado': ListingStatus.sold.name,
          'actualizadoEn': FieldValue.serverTimestamp(),
        });
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              '¡Producto marcado como vendido! Ahora se ve en Inicio.',
            ),
          ),
        );
      }
    } on FirebaseException catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo actualizar el estado del anuncio.');
      }
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message.toString());
    } finally {
      if (mounted) setState(() => _markingSold = false);
    }
  }

  Future<void> _report(Listing currentListing) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ListingReportPage(
          uid: widget.uid,
          listing: currentListing,
          conversationId: _conversationId,
          reportedUid: _otherParticipantUid,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.listing.sellerId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Conversación')),
        body: const MarketplaceNotice(
          title: 'Abre una conversación desde una cuenta compradora',
          icon: Icons.chat_bubble_outline,
        ),
      );
    }
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _listingRef.snapshots(),
      builder: (context, listingSnapshot) {
        final liveListing = listingSnapshot.data?.data() == null
            ? widget.listing
            : Listing(widget.listing.id, listingSnapshot.data!.data()!);
        final isSold = liveListing.status == ListingStatus.sold;
        final canMarkSold =
            _isSeller &&
            (liveListing.status == ListingStatus.approved ||
                liveListing.status == ListingStatus.paused);
        final photo = decodeListingPhoto(liveListing.imageUrl);

        return Scaffold(
          appBar: AppBar(
            title: Text(
              liveListing.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: 'Reportar conversación',
                onPressed: () => _report(liveListing),
                icon: const Icon(
                  Icons.flag_outlined,
                  color: marketplaceCrimson,
                ),
              ),
              if (canMarkSold)
                IconButton(
                  tooltip: 'Marcar como vendido',
                  onPressed: _markingSold ? null : _markSold,
                  icon: const Icon(
                    Icons.sell_outlined,
                    color: marketplaceTeal,
                  ),
                ),
            ],
          ),
          body: Column(
            children: [
              if (_markingSold) const LinearProgressIndicator(minHeight: 2),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox.square(
                        dimension: 48,
                        child: photo == null
                            ? Container(
                                color: Theme.of(
                                  context,
                                ).colorScheme.primaryContainer,
                                child: const Icon(Icons.devices_other),
                              )
                            : Image.memory(photo, fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            liveListing.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Row(
                            children: [
                              if (liveListing.priceInCents case final price?)
                                Text(
                                  'Bs ${formatPrice(price)} · ',
                                  style: const TextStyle(
                                    color: marketplaceTeal,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              Text(
                                isSold ? 'Vendido' : 'Disponible',
                                style: TextStyle(
                                  color: isSold
                                      ? marketplaceCrimson
                                      : marketplaceTeal,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (canMarkSold)
                      FilledButton.tonalIcon(
                        onPressed: _markingSold ? null : _markSold,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        icon: const Icon(Icons.sell_outlined, size: 18),
                        label: const Text('Marcar vendido'),
                      )
                    else if (isSold)
                      Chip(
                        avatar: const Icon(
                          Icons.check_circle,
                          size: 16,
                          color: marketplaceCrimson,
                        ),
                        label: const Text('Vendido'),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  stream: _conversation.snapshots(),
                  builder: (context, conversation) {
                    if (conversation.hasError) {
                      return const MarketplaceNotice(
                        title: 'Inicia o verifica la conversación',
                        description:
                            'Si es tu primer mensaje, escríbelo abajo. Si el error continúa, publica las reglas actualizadas de Firestore.',
                        icon: Icons.chat_bubble_outline,
                      );
                    }
                    if (!conversation.hasData) {
                      return const MarketplaceNotice(
                        title: 'Cargando mensajes',
                        loading: true,
                      );
                    }
                    if (!conversation.data!.exists) {
                      return const MarketplaceNotice(
                        title: 'Inicia la conversación',
                        description:
                            'Escribe tu primer mensaje para coordinar con el vendedor.',
                        icon: Icons.chat_bubble_outline,
                      );
                    }
                    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: _conversation
                          .collection('mensajes')
                          .orderBy('creadoEn')
                          .snapshots(),
                      builder: (context, messages) {
                        if (messages.hasError) {
                          return const MarketplaceNotice(
                            title: 'No se pudieron cargar los mensajes',
                            icon: Icons.sync_problem_outlined,
                          );
                        }
                        if (!messages.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        return ListView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
                          itemCount: messages.data!.docs.length,
                          itemBuilder: (context, index) {
                            final doc = messages.data!.docs[index];
                            final data = doc.data();
                            final mine = data['emisorUid'] == widget.uid;
                            return AnimatedEntrance(
                              index: index,
                              offsetY: 8,
                              child: Align(
                                alignment: mine
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    maxWidth: 560,
                                  ),
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 5,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: mine
                                        ? const LinearGradient(
                                            colors: [
                                              marketplaceTeal,
                                              Color(0xFF047857),
                                            ],
                                          )
                                        : null,
                                    color: mine ? null : Colors.white,
                                    border: mine
                                        ? null
                                        : Border.all(
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.outlineVariant,
                                          ),
                                    borderRadius: BorderRadius.circular(18),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: .04,
                                        ),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    data['texto'] is String
                                        ? data['texto'] as String
                                        : '',
                                    style: TextStyle(
                                      color: mine
                                          ? Colors.white
                                          : marketplaceInk,
                                      fontSize: 15.5,
                                      height: 1.35,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
                  child: Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              Container(
                color: Colors.white,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _message,
                            enabled: !_sending && !isSold,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(),
                            minLines: 1,
                            maxLines: 4,
                            maxLength: 1000,
                            decoration: InputDecoration(
                              hintText: isSold
                                  ? 'Este equipo ya fue marcado como vendido'
                                  : 'Escribe un mensaje...',
                              counterText: '',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          tooltip: 'Enviar mensaje',
                          onPressed: _sending || isSold ? null : _send,
                          icon: _sending
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.send_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class MarketplaceConversationsPage extends StatelessWidget {
  const MarketplaceConversationsPage({
    super.key,
    required this.uid,
    this.filterListingId,
  });

  final String uid;
  final String? filterListingId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mis conversaciones')),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: firestore
          .collection('conversaciones')
          .where('participantes', arrayContains: uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const MarketplaceNotice(
            title: 'No se pudieron cargar tus conversaciones',
            icon: Icons.cloud_off_outlined,
          );
        }
        if (!snapshot.hasData) {
          return const MarketplaceNotice(
            title: 'Cargando conversaciones',
            loading: true,
          );
        }
        final docs =
            snapshot.data!.docs
                .where(
                  (doc) =>
                      filterListingId == null ||
                      doc.data()['anuncioId'] == filterListingId,
                )
                .toList()
              ..sort((a, b) {
                final at = a.data()['actualizadoEn'] ?? a.data()['creadoEn'];
                final bt = b.data()['actualizadoEn'] ?? b.data()['creadoEn'];
                final aMs = at is Timestamp ? at.millisecondsSinceEpoch : 0;
                final bMs = bt is Timestamp ? bt.millisecondsSinceEpoch : 0;
                return bMs.compareTo(aMs);
              });
        if (docs.isEmpty) {
          return MarketplaceNotice(
            title: filterListingId == null
                ? 'Todavía no tienes conversaciones'
                : 'Aún no hay mensajes para este equipo',
            description: filterListingId == null
                ? 'Desde un anuncio, pulsa Enviar mensaje para hablar con el vendedor.'
                : 'Cuando un comprador te escriba, la conversación aparecerá aquí.',
            icon: Icons.chat_bubble_outline,
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView.separated(
              padding: const EdgeInsets.all(14),
              itemCount: docs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final doc = docs[index];
                final data = doc.data();
                final listingId = data['anuncioId'];
                if (listingId is! String) return const SizedBox.shrink();
                return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  future: firestore.collection('listings').doc(listingId).get(),
                  builder: (context, listingSnapshot) {
                    final docExists = listingSnapshot.data?.exists == true;
                    final rawData = listingSnapshot.data?.data();
                    final listing = Listing(
                      listingId,
                      rawData ??
                          {
                            'propietarioUid': data['vendedorUid'],
                            'titulo': data['tituloAnuncio'] ?? 'Equipo',
                            'estado': (listingSnapshot.hasData && !docExists)
                                ? ListingStatus.sold.name
                                : ListingStatus.approved.name,
                          },
                    );
                    final isSeller = uid == data['vendedorUid'];
                    final lastMsg = data['ultimoMensaje'];
                    return AnimatedEntrance(
                      index: index,
                      child: HoverScaleCard(
                        glowColor: marketplaceTeal,
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => MarketplaceChatPage(
                              uid: uid,
                              listing: listing,
                              buyerUid: data['compradorUid'] is String
                                  ? data['compradorUid'] as String
                                  : null,
                            ),
                          ),
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: marketplaceTeal.withValues(
                              alpha: .12,
                            ),
                            foregroundColor: marketplaceTeal,
                            child: Icon(
                              isSeller
                                  ? Icons.storefront_outlined
                                  : Icons.chat_bubble_outline,
                            ),
                          ),
                          title: Text(
                            data['tituloAnuncio'] is String
                                ? data['tituloAnuncio'] as String
                                : 'Equipo',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            lastMsg is String && lastMsg.isNotEmpty
                                ? lastMsg
                                : (isSeller
                                      ? 'Conversación con comprador'
                                      : 'Conversación con vendedor'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: listing.status == ListingStatus.sold
                              ? const Chip(
                                  label: Text('Vendido'),
                                  visualDensity: VisualDensity.compact,
                                )
                              : const Icon(Icons.chevron_right),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        );
      },
    ),
  );
}
