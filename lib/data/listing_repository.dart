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
    String? listingId,
    String? proofPhoto,
    String serial = '',
    String imei = '',
  }) async {
    final user = auth.currentUser;
    if (user == null) throw StateError('Inicia sesión antes de publicar.');
    final ad = firestore.collection('listings').doc(listingId);
    final review = firestore.collection('revisionesPropiedad').doc(ad.id);
    const locations = {
      'Centro': (-17.3935, -66.1570),
      'Cala Cala': (-17.3678, -66.1636),
      'Tiquipaya': (-17.3380, -66.2158),
    };
    final coordinates = locations[location]!;
    final listing = <String, dynamic>{
      'titulo': title,
      'descripcion': description,
      'imagenURL': photo,
      'categoria': category,
      'precio': price,
      'estadoEquipo': condition,
      'ubicacion': location,
      'latitud': coordinates.$1,
      'longitud': coordinates.$2,
      'estado': 'pending',
    };
    final evidence = <String, dynamic>{
      'comprobante': proof,
      'fotoComprobante': proofPhoto,
      'serial': serial,
      'imei': imei,
      'actualizadoEn': FieldValue.serverTimestamp(),
    };
    final batch = firestore.batch();
    if (listingId == null) {
      batch.set(ad, {
        ...listing,
        'propietarioUid': user.uid,
        'creadoEn': FieldValue.serverTimestamp(),
      });
      batch.set(review, {
        ...evidence,
        'propietarioUid': user.uid,
        'creadoEn': FieldValue.serverTimestamp(),
      });
    } else {
      batch.update(ad, listing);
      batch.update(review, {
        ...evidence,
        'motivoRevision': FieldValue.delete(),
      });
    }
    await batch.commit();
  }

  Future<void> requestPurchase(
    String listingId,
    String sellerUid,
    String message,
  ) async {
    final user = auth.currentUser;
    if (user == null) {
      throw StateError('Inicia sesión para solicitar la compra.');
    }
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
    if (user == null) {
      throw StateError('Inicia sesión para reportar el anuncio.');
    }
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

  Stream<bool> watchSuperUser(String uid) => firestore
      .collection('roles')
      .doc(uid)
      .snapshots()
      .map((doc) => doc.data()?['role'] == 'superUsuario');

  Future<Map<String, dynamic>?> getProof(String id) async =>
      (await firestore.collection('revisionesPropiedad').doc(id).get()).data();

  Stream<String?> watchReason(String id) => firestore
      .collection('revisionesPropiedad')
      .doc(id)
      .snapshots()
      .map((doc) => doc.data()?['motivoRevision'] as String?);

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

  Future<void> moderateListing(
    String id,
    String status,
    String reason, {
    required Timestamp? proofVersion,
  }) => firestore.runTransaction((transaction) async {
    final proof = firestore.collection('revisionesPropiedad').doc(id);
    final current = await transaction.get(proof);
    if (!current.exists || current.data()?['actualizadoEn'] != proofVersion) {
      throw const FormatException('El comprobante cambi? durante la revisión.');
    }
    transaction.update(firestore.collection('listings').doc(id), {
      'estado': status,
    });
    if (status != 'approved') {
      transaction.update(proof, {
        'motivoRevision': reason,
        'actualizadoEn': FieldValue.serverTimestamp(),
      });
    }
  });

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
