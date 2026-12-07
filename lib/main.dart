import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'listing_photo.dart';
import 'submission_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final ads = FirebaseFirestore.instance.collection('listings');
  runApp(
    MyApp(
      publishedAds: ads
          .where('estado', isEqualTo: 'approved')
          .snapshots()
          .map((snapshot) => snapshot.docs.map((doc) => doc.data()).toList()),
      submissionPage: (_) {
        final ad = ads.doc();
        return SubmissionPage(
          onSubmit: (title, description, proof, photo) =>
              _submitListing(ad, title, description, proof, photo),
        );
      },
    ),
  );
}

Future<void> _submitListing(
  DocumentReference<Map<String, dynamic>> ad,
  String title,
  String description,
  String proof,
  String photo,
) async {
  final auth = FirebaseAuth.instance;
  final user =
      await auth.authStateChanges().first ??
      (await auth.signInAnonymously()).user!;
  final firestore = ad.firestore;
  final review = firestore.collection('revisionesPropiedad').doc(ad.id);
  final batch = firestore.batch()
    ..set(ad, {
      'titulo': title,
      'descripcion': description,
      'imagenURL': photo,
      'propietarioUid': user.uid,
      'estado': 'pending',
    })
    ..set(review, {'comprobante': proof, 'propietarioUid': user.uid});
  await batch.commit();
}

class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    required this.publishedAds,
    required this.submissionPage,
  });

  final Stream<List<Map<String, dynamic>>> publishedAds;
  final WidgetBuilder submissionPage;

  @override
  Widget build(BuildContext context) {
    const title = 'ReUsa Cocha';
    return MaterialApp(
      title: title,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      home: Scaffold(
        appBar: AppBar(title: const Text(title)),
        body: StreamBuilder(
          stream: publishedAds,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                child: Text('No se pudieron cargar los anuncios'),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final ads = snapshot.data!;
            if (ads.isEmpty) {
              return const Center(child: Text('Aún no hay equipos publicados'));
            }
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1440),
                child: LayoutBuilder(
                  builder: (context, constraints) => GridView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: (constraints.maxWidth / 280)
                          .floor()
                          .clamp(1, 5),
                      mainAxisExtent: 300,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                    ),
                    itemCount: ads.length,
                    itemBuilder: (context, index) =>
                        _ListingCard(ad: ads[index]),
                  ),
                ),
              ),
            );
          },
        ),
        floatingActionButton: Builder(
          builder: (context) => FloatingActionButton.extended(
            onPressed: () => Navigator.of(
              context,
            ).push<void>(MaterialPageRoute(builder: submissionPage)),
            icon: const Icon(Icons.add),
            label: const Text('Nuevo anuncio'),
          ),
        ),
      ),
    );
  }
}

class _ListingCard extends StatelessWidget {
  const _ListingCard({required this.ad});

  final Map<String, dynamic> ad;

  @override
  Widget build(BuildContext context) {
    final title = ad['titulo'] as String? ?? 'Equipo';
    final description = ad['descripcion'] as String? ?? '';
    final photo = decodeListingPhoto(ad['imagenURL']);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(child: Text(description)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cerrar'),
              ),
            ],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: photo == null
                  ? const Icon(Icons.image_not_supported_outlined)
                  : Image.memory(
                      photo,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
                    ),
            ),
            ListTile(
              title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
