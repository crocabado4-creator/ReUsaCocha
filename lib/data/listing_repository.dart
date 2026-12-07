import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'local_listing_store.dart';

class ListingRepository {
  ListingRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : firestore = firestore ?? FirebaseFirestore.instance,
      auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore firestore;
  final FirebaseAuth auth;
  final LocalListingStore local = LocalListingStore();

  Stream<List<Map<String, dynamic>>> watchApproved() async* {
    try {
      final cached = await local.read();
      if (cached.isNotEmpty) yield cached;
    } catch (_) {
      // The cloud stream remains available if local storage is unavailable.
    }
    yield* firestore
        .collection('listings')
        .where('estado', isEqualTo: 'approved')
        .snapshots()
        .asyncMap((snapshot) async {
          final items = snapshot.docs
              .map((doc) => {...doc.data(), 'id': doc.id, 'creadoEn': null})
              .toList();
          try {
            await local.save(items);
          } catch (_) {}
          return items;
        });
  }

  Future<void> submit({
    required String title,
    required String description,
    required String proof,
    required String photo,
    required String category,
    required int price,
    required String condition,
    required String location,
  }) async {
    final user = auth.currentUser;
    if (user == null) throw StateError('Inicia sesión antes de publicar.');
    final ad = firestore.collection('listings').doc();
    final review = firestore.collection('revisionesPropiedad').doc(ad.id);
    const locations = {
      'Centro': (-17.3935, -66.1570),
      'Cala Cala': (-17.3678, -66.1636),
      'Tiquipaya': (-17.3380, -66.2158),
    };
    final coordinates = locations[location] ?? locations['Centro']!;
    final batch = firestore.batch()
      ..set(ad, {
        'titulo': title,
        'descripcion': description,
        'imagenURL': photo,
        'categoria': category,
        'precio': price,
        'estadoEquipo': condition,
        'ubicacion': location,
        'latitud': coordinates.$1,
        'longitud': coordinates.$2,
        'propietarioUid': user.uid,
        'estado': 'pending',
        'creadoEn': FieldValue.serverTimestamp(),
      })
      ..set(review, {
        'comprobante': proof,
        'propietarioUid': user.uid,
        'creadoEn': FieldValue.serverTimestamp(),
      });
    await batch.commit();
  }

  Future<void> requestPurchase(
    String listingId,
    String sellerUid,
    String message,
  ) async {
    final user = auth.currentUser;
    if (user == null)
      throw StateError('Inicia sesión para solicitar la compra.');
    await firestore.collection('solicitudesCompra').add({
      'listingId': listingId,
      'compradorUid': user.uid,
      'vendedorUid': sellerUid,
      'mensaje': message.trim(),
      'estado': 'pending',
      'creadoEn': FieldValue.serverTimestamp(),
    });
  }

  Future<void> reportListing(String listingId, String reason) async {
    final user = auth.currentUser;
    if (user == null)
      throw StateError('Inicia sesión para reportar el anuncio.');
    await firestore.collection('reportes').add({
      'listingId': listingId,
      'reportanteUid': user.uid,
      'motivo': reason.trim(),
      'estado': 'pending',
      'creadoEn': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> watchPending() =>
      firestore
          .collection('listings')
          .where('estado', isEqualTo: 'pending')
          .snapshots()
          .map((snapshot) => snapshot.docs);

  Future<String?> getProof(String id) async =>
      (await firestore.collection('revisionesPropiedad').doc(id).get())
              .data()?['comprobante']
          as String?;

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> watchMyListings() {
    final uid = auth.currentUser?.uid;
    if (uid == null) return const Stream.empty();
    return firestore
        .collection('listings')
        .where('propietarioUid', isEqualTo: uid)
        .snapshots()
        .map((snapshot) => snapshot.docs);
  }

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> watchMyRequests() {
    final uid = auth.currentUser?.uid;
    if (uid == null) return const Stream.empty();
    return firestore
        .collection('solicitudesCompra')
        .where('vendedorUid', isEqualTo: uid)
        .snapshots()
        .map((snapshot) => snapshot.docs);
  }

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  watchPendingReports() => firestore
      .collection('reportes')
      .where('estado', isEqualTo: 'pending')
      .snapshots()
      .map((snapshot) => snapshot.docs);

  Future<void> updateRequest(String id, String status) => firestore
      .collection('solicitudesCompra')
      .doc(id)
      .update({'estado': status});

  Future<void> markSold(String id) =>
      firestore.collection('listings').doc(id).update({'estado': 'sold'});

  Future<void> moderateListing(String id, String status) =>
      firestore.collection('listings').doc(id).update({'estado': status});

  Future<void> resolveReport(String reportId, String listingId) async {
    final batch = firestore.batch()
      ..update(firestore.collection('reportes').doc(reportId), {
        'estado': 'resolved',
      })
      ..update(firestore.collection('listings').doc(listingId), {
        'estado': 'removed',
      });
    await batch.commit();
  }
}
