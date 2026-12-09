import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import 'data/listing_repository.dart';
import 'firebase_options.dart';
import 'listing_photo.dart';
import 'submission_page.dart';

late final ListingRepository _repository;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const emulated = bool.fromEnvironment('FIREBASE_EMULATORS');
  final app = await Firebase.initializeApp(
    name: emulated ? 'reusa-demo' : null,
    options: emulated
        ? const FirebaseOptions(
            apiKey: 'demo-key',
            appId: '1:1234567890:web:1234567890',
            messagingSenderId: '1234567890',
            projectId: 'demo-reusa-cocha',
          )
        : DefaultFirebaseOptions.currentPlatform,
  );
  final auth = FirebaseAuth.instanceFor(app: app);
  final firestore = FirebaseFirestore.instanceFor(app: app);
  if (emulated) {
    const host = String.fromEnvironment(
      'FIREBASE_HOST',
      defaultValue: '127.0.0.1',
    );
    firestore.useFirestoreEmulator(host, 8080);
    await auth.useAuthEmulator(host, 9099);
  }
  _repository = ListingRepository(auth: auth, firestore: firestore);
  runApp(const ReUsaApp());
}

/// Four primary destinations, with a detail route nested in the same shell.
class ReUsaApp extends StatefulWidget {
  const ReUsaApp({super.key});

  @override
  State<ReUsaApp> createState() => _ReUsaAppState();
}

class _ReUsaAppState extends State<ReUsaApp> {
  late final GoRouter _router = GoRouter(
    routes: [
      ShellRoute(
        builder: (context, state, child) =>
            _AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(path: '/', builder: (_, _) => const CatalogPage()),
          GoRoute(path: '/mapa', builder: (_, _) => const MapPage()),
          GoRoute(path: '/publicar', builder: (_, _) => const PublishPage()),
          GoRoute(path: '/cuenta', builder: (_, _) => const AccountPage()),
          GoRoute(path: '/revision', builder: (_, _) => const ReviewPage()),
          GoRoute(
            path: '/equipo/:id',
            builder: (_, state) => ListingDetailPage(
              listing: (state.extra! as Map<String, dynamic>),
            ),
          ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'ReUsa Cocha',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff19796b)),
      useMaterial3: true,
    ),
    routerConfig: _router,
  );
}

class _AppShell extends StatelessWidget {
  const _AppShell({required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final index = switch (location) {
      '/mapa' => 1,
      '/publicar' => 2,
      '/cuenta' || '/revision' => 3,
      _ => 0,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('ReUsa Cocha'), centerTitle: false),
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => context.go(switch (i) {
          1 => '/mapa',
          2 => '/publicar',
          3 => '/cuenta',
          _ => '/',
        }),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            label: 'Catálogo',
          ),
          NavigationDestination(icon: Icon(Icons.map_outlined), label: 'Mapa'),
          NavigationDestination(
            icon: Icon(Icons.add_circle_outline),
            label: 'Publicar',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Cuenta',
          ),
        ],
      ),
    );
  }
}

class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});
  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  String _query = '';
  String _category = 'Todas';
  String _priceFilter = 'Cualquier precio';

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<List<Map<String, dynamic>>>(
    stream: _repository.watchApproved(),
    builder: (context, snapshot) {
      if (snapshot.hasError && !snapshot.hasData) {
        return const Center(
          child: Text(
            'No se pudieron cargar los anuncios. Revisa tu conexión.',
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final ads = snapshot.data!.where((ad) {
        final text = '${ad['titulo'] ?? ''} ${ad['descripcion'] ?? ''}'
            .toLowerCase();
        final price = (ad['precio'] as num?)?.toInt() ?? 0;
        final priceMatches = switch (_priceFilter) {
          'Hasta Bs 500' => price <= 500,
          'Bs 501–1500' => price > 500 && price <= 1500,
          'Más de Bs 1500' => price > 1500,
          _ => true,
        };
        return text.contains(_query.toLowerCase()) &&
            priceMatches &&
            (_category == 'Todas' || ad['categoria'] == _category);
      }).toList();
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Buscar equipos',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      DropdownButton<String>(
                        value: _category,
                        items:
                            const [
                                  'Todas',
                                  'Celulares',
                                  'Computadoras',
                                  'Tablets',
                                  'Audio',
                                  'Otros',
                                ]
                                .map(
                                  (v) => DropdownMenuItem(
                                    value: v,
                                    child: Text(v),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) =>
                            setState(() => _category = v ?? 'Todas'),
                      ),
                      const SizedBox(width: 18),
                      DropdownButton<String>(
                        value: _priceFilter,
                        items:
                            const [
                                  'Cualquier precio',
                                  'Hasta Bs 500',
                                  'Bs 501–1500',
                                  'Más de Bs 1500',
                                ]
                                .map(
                                  (v) => DropdownMenuItem(
                                    value: v,
                                    child: Text(v),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) => setState(
                          () => _priceFilter = v ?? 'Cualquier precio',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ads.isEmpty
                ? const Center(
                    child: Text('Aún no hay equipos aprobados que coincidan.'),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) => GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: (constraints.maxWidth / 290)
                            .floor()
                            .clamp(1, 5),
                        mainAxisExtent: 310,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: ads.length,
                      itemBuilder: (_, i) => _ListingCard(listing: ads[i]),
                    ),
                  ),
          ),
        ],
      );
    },
  );
}

class _ListingCard extends StatelessWidget {
  const _ListingCard({required this.listing});
  final Map<String, dynamic> listing;
  @override
  Widget build(BuildContext context) {
    final raw = listing['imagenURL'];
    final isData = raw is String && raw.startsWith('data:image/jpeg;base64,');
    final data = isData ? decodeListingPhoto(raw) : null;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            context.push('/equipo/${listing['id'] ?? ''}', extra: listing),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: raw is String && raw.startsWith('https://')
                  ? Image.network(
                      raw,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
                    )
                  : data != null
                  ? Image.memory(data, fit: BoxFit.cover)
                  : const Icon(Icons.image_not_supported_outlined),
            ),
            ListTile(
              title: Text(
                '${listing['titulo'] ?? 'Equipo'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                'Bs ${listing['precio'] ?? 'Consultar'} · ${listing['categoria'] ?? 'Electrónica'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PublishPage extends StatelessWidget {
  const PublishPage({super.key});
  @override
  Widget build(BuildContext context) {
    return _SessionView(
      builder: (context, user) => user == null
          ? const _ProtectedNotice(
              message: 'Inicia sesión para publicar un equipo.',
            )
          : SubmissionPage(key: ValueKey(user.uid), repository: _repository),
    );
  }
}

class _SessionView extends StatelessWidget {
  const _SessionView({required this.builder});
  final Widget Function(BuildContext, User?) builder;

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: _repository.auth.authStateChanges(),
    builder: (context, session) {
      if (session.hasError) {
        return const Center(child: Text('No se pudo consultar la sesión.'));
      }
      if (session.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      return builder(context, session.data);
    },
  );
}

class _ProtectedNotice extends StatelessWidget {
  const _ProtectedNotice({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_outline, size: 48),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => context.go('/cuenta'),
            child: const Text('Ir a mi cuenta'),
          ),
        ],
      ),
    ),
  );
}

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) => _SessionView(
    builder: (_, user) => _AccountSession(key: ValueKey(user?.uid), user: user),
  );
}

class _AccountSession extends StatefulWidget {
  const _AccountSession({super.key, required this.user});
  final User? user;
  @override
  State<_AccountSession> createState() => _AccountPageState();
}

class _AccountPageState extends State<_AccountSession> {
  final _authForm = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _authenticate() async {
    if (_busy || !_authForm.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_register) {
        await _repository.auth.createUserWithEmailAndPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
      } else {
        await _repository.auth.signInWithEmailAndPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(
          () => _error = switch (e.code) {
            'invalid-email' => 'Introduce un correo válido.',
            'email-already-in-use' => 'Ya existe una cuenta con ese correo.',
            'weak-password' =>
              'La contraseña no cumple los requisitos de seguridad.',
            'invalid-credential' ||
            'wrong-password' ||
            'user-not-found' => 'El correo o la contraseña son incorrectos.',
            'user-disabled' => 'Esta cuenta está deshabilitada.',
            'network-request-failed' =>
              'Revisa tu conexión e intenta de nuevo.',
            'too-many-requests' => 'Demasiados intentos. Intenta más tarde.',
            _ =>
              _register
                  ? 'No se pudo crear la cuenta.'
                  : 'No se pudo iniciar sesión.',
          },
        );
      }
    } catch (_) {
      setState(() => _error = 'Ocurrió un error. Intenta nuevamente.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    if (user != null) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(24),
            shrinkWrap: true,
            children: [
              const Icon(Icons.account_circle_outlined, size: 64),
              Text(
                user.email ?? 'Cuenta autenticada',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () async {
                  try {
                    await _repository.auth.signOut();
                  } on FirebaseAuthException {
                    if (context.mounted) {
                      _actionError(context, 'No se pudo cerrar la sesión.');
                    }
                  }
                },
                icon: const Icon(Icons.logout),
                label: const Text('Cerrar sesión'),
              ),
              StreamBuilder<bool>(
                stream: _repository.watchSuperUser(user.uid),
                builder: (context, role) {
                  if (role.hasError) {
                    return const Text('No se pudo consultar el rol.');
                  }
                  if (role.data != true) return const SizedBox.shrink();
                  return TextButton(
                    onPressed: () => context.go('/revision'),
                    child: const Text('Panel de revisión'),
                  );
                },
              ),
              const Divider(height: 32),
              const Text(
                'Mis anuncios',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
              StreamBuilder(
                stream: _repository.watchMyListings(),
                builder: (context, ads) {
                  if (ads.hasError) {
                    return const Text('No se pudieron cargar tus anuncios.');
                  }
                  if (!ads.hasData) return const LinearProgressIndicator();
                  if (ads.data!.isEmpty) {
                    return const Text('Todavía no publicaste equipos.');
                  }
                  return Column(
                    children: ads.data!.map((doc) {
                      final data = doc.data();
                      final status = '${data['estado'] ?? 'pending'}';
                      return ListTile(
                        title: Text('${data['titulo'] ?? 'Equipo'}'),
                        subtitle:
                            status == 'correctionRequested' ||
                                status == 'rejected'
                            ? StreamBuilder<String?>(
                                stream: _repository.watchReason(doc.id),
                                builder: (_, reason) => Text(
                                  [
                                    _listingStatus(status),
                                    if (reason.hasError)
                                      'No se pudo leer el motivo.',
                                    ?reason.data,
                                  ].join('\n'),
                                ),
                              )
                            : Text(_listingStatus(status)),
                        trailing: status == 'approved'
                            ? TextButton(
                                onPressed: () async {
                                  try {
                                    await _repository.markSold(doc.id);
                                    if (mounted) setState(() {});
                                  } catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'No se pudo marcar como vendido: $e',
                                          ),
                                        ),
                                      );
                                    }
                                  }
                                },
                                child: const Text('Marcar vendido'),
                              )
                            : status == 'correctionRequested'
                            ? TextButton(
                                onPressed: () =>
                                    _correct(context, doc.id, data),
                                child: const Text('Corregir'),
                              )
                            : null,
                      );
                    }).toList(),
                  );
                },
              ),
              const Divider(height: 32),
              const Text(
                'Solicitudes de compra recibidas',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
              StreamBuilder(
                stream: _repository.watchMyRequests(),
                builder: (context, requests) {
                  if (requests.hasError) {
                    return const Text('No se pudieron cargar las solicitudes.');
                  }
                  if (!requests.hasData) return const LinearProgressIndicator();
                  if (requests.data!.isEmpty) {
                    return const Text('No tienes solicitudes nuevas.');
                  }
                  return Column(
                    children: requests.data!.map((doc) {
                      final status = '${doc.data()['estado'] ?? 'pending'}';
                      return ListTile(
                        title: Text('${doc.data()['mensaje'] ?? 'Solicitud'}'),
                        subtitle: Text('Estado: $status'),
                        trailing: status == 'pending'
                            ? Wrap(
                                children: [
                                  IconButton(
                                    tooltip: 'Aceptar',
                                    onPressed: () async {
                                      await _repository.updateRequest(
                                        doc.id,
                                        'accepted',
                                      );
                                      if (mounted) setState(() {});
                                    },
                                    icon: const Icon(Icons.check),
                                  ),
                                  IconButton(
                                    tooltip: 'Rechazar',
                                    onPressed: () async {
                                      await _repository.updateRequest(
                                        doc.id,
                                        'rejected',
                                      );
                                      if (mounted) setState(() {});
                                    },
                                    icon: const Icon(Icons.close),
                                  ),
                                ],
                              )
                            : null,
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Form(
          key: _authForm,
          child: ListView(
            padding: const EdgeInsets.all(24),
            shrinkWrap: true,
            children: [
              Text(
                _register ? 'Crear cuenta' : 'Iniciar sesión',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                enabled: !_busy,
                validator: (value) =>
                    RegExp(
                      r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                    ).hasMatch(value?.trim() ?? '')
                    ? null
                    : 'Introduce un correo válido.',
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Correo'),
              ),
              TextFormField(
                controller: _password,
                enabled: !_busy,
                validator: (value) => (value?.length ?? 0) < (_register ? 6 : 1)
                    ? (_register
                          ? 'Introduce al menos seis caracteres.'
                          : 'Introduce tu contraseña.')
                    : null,
                onFieldSubmitted: (_) => _authenticate(),
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Contraseña (mínimo 6 caracteres)',
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : _authenticate,
                child: _busy
                    ? const CircularProgressIndicator()
                    : Text(_register ? 'Registrarme' : 'Entrar'),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _register = !_register;
                        _error = null;
                      }),
                child: Text(_register ? 'Ya tengo cuenta' : 'Crear cuenta'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _listingStatus(String status) => switch (status) {
  'pending' => 'En revisión',
  'correctionRequested' => 'Corrección solicitada',
  'approved' => 'Aprobado',
  'rejected' => 'Rechazado',
  'sold' => 'Vendido',
  'removed' => 'Retirado',
  _ => 'Estado desconocido',
};

void _actionError(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> _correct(
  BuildContext context,
  String id,
  Map<String, dynamic> listing,
) async {
  try {
    final evidence = await _repository.getProof(id);
    if (!context.mounted) return;
    if (evidence == null) {
      _actionError(context, 'No se encontró el comprobante.');
      return;
    }
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute(
        builder: (_) => SubmissionPage(
          repository: _repository,
          listingId: id,
          listing: listing,
          evidence: evidence,
        ),
      ),
    );
  } on FirebaseException {
    if (context.mounted) {
      _actionError(context, 'No se pudo abrir la corrección.');
    }
  }
}

class ListingDetailPage extends StatelessWidget {
  const ListingDetailPage({super.key, required this.listing});
  final Map<String, dynamic> listing;
  @override
  Widget build(BuildContext context) {
    final photo = listing['imagenURL'] as String? ?? '';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (photo.startsWith('https://'))
          Image.network(photo, height: 260, fit: BoxFit.cover)
        else if (decodeListingPhoto(photo) case final bytes?)
          Image.memory(bytes, height: 260, fit: BoxFit.cover),
        Text(
          '${listing['titulo'] ?? 'Equipo'}',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        Text(
          'Bs ${listing['precio'] ?? 'Consultar'} · ${listing['estadoEquipo'] ?? 'Usado'}',
        ),
        Text('Categoría: ${listing['categoria'] ?? 'Otros'}'),
        Text('Zona aproximada: ${listing['ubicacion'] ?? 'Cochabamba'}'),
        const SizedBox(height: 8),
        Text('${listing['descripcion'] ?? ''}'),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => _action(
            context,
            'Solicitar compra',
            (text) => _repository.requestPurchase(
              '${listing['id']}',
              '${listing['propietarioUid']}',
              text,
            ),
          ),
          icon: const Icon(Icons.shopping_bag_outlined),
          label: const Text('Solicitar compra'),
        ),
        OutlinedButton.icon(
          onPressed: () => _action(
            context,
            'Motivo del reporte',
            (text) => _repository.reportListing('${listing['id']}', text),
          ),
          icon: const Icon(Icons.flag_outlined),
          label: const Text('Reportar anuncio'),
        ),
      ],
    );
  }
}

Future<void> _action(
  BuildContext context,
  String title,
  Future<void> Function(String) send,
) async {
  if (_repository.auth.currentUser == null) {
    context.go('/cuenta');
    return;
  }
  final controller = TextEditingController();
  final value = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        maxLines: 3,
        decoration: const InputDecoration(hintText: 'Escribe un mensaje breve'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: const Text('Enviar'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (value == null || value.trim().isEmpty) return;
  try {
    await send(value);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Se registró tu solicitud.')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

class MapPage extends StatelessWidget {
  const MapPage({super.key});
  static const _cochabamba = LatLng(-17.3935, -66.1570);
  @override
  Widget build(BuildContext context) =>
      StreamBuilder<List<Map<String, dynamic>>>(
        stream: _repository.watchApproved(),
        builder: (context, snapshot) {
          if (snapshot.hasError && !snapshot.hasData) {
            return const Center(child: Text('No se pudo cargar el mapa.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return FlutterMap(
            options: const MapOptions(
              initialCenter: _cochabamba,
              initialZoom: 12,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.reusa_cocha',
              ),
              MarkerLayer(
                markers: snapshot.data!
                    .map(
                      (ad) => Marker(
                        point: LatLng(
                          (ad['latitud'] as num?)?.toDouble() ??
                              _cochabamba.latitude,
                          (ad['longitud'] as num?)?.toDouble() ??
                              _cochabamba.longitude,
                        ),
                        width: 48,
                        height: 48,
                        child: IconButton(
                          tooltip: '${ad['titulo']}',
                          icon: const Icon(
                            Icons.location_on,
                            color: Colors.teal,
                            size: 36,
                          ),
                          onPressed: () =>
                              context.push('/equipo/${ad['id']}', extra: ad),
                        ),
                      ),
                    )
                    .toList(),
              ),
              SimpleAttributionLayer.singleLink(
                text: '© OpenStreetMap contributors',
                showFlutterMapPrefix: true,
              ),
            ],
          );
        },
      );
}

class ReviewPage extends StatelessWidget {
  const ReviewPage({super.key});
  @override
  Widget build(BuildContext context) {
    return _SessionView(
      builder: (context, user) {
        if (user == null) {
          return const _ProtectedNotice(
            message: 'Inicia sesión para acceder al panel de revisión.',
          );
        }
        return StreamBuilder<bool>(
          key: ValueKey(user.uid),
          stream: _repository.watchSuperUser(user.uid),
          builder: (_, role) {
            if (role.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (role.hasError || role.data != true) {
              return const Center(
                child: Text('El panel requiere el rol superUsuario.'),
              );
            }
            return const _ReviewQueue();
          },
        );
      },
    );
  }
}

class _ReviewQueue extends StatelessWidget {
  const _ReviewQueue();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _repository.watchPending(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('No se pudo cargar la cola de revisión.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListView(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Anuncios pendientes',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
            ),
            if (snapshot.data!.isEmpty)
              const ListTile(title: Text('No hay anuncios pendientes.')),
            ...snapshot.data!.map(
              (doc) => ListTile(
                title: Text('${doc.data()['titulo'] ?? 'Equipo'}'),
                subtitle: Text(
                  '${doc.data()['categoria'] ?? ''} · Bs ${doc.data()['precio'] ?? ''}',
                ),
                trailing: TextButton(
                  onPressed: () => _openReview(context, doc.id, doc.data()),
                  child: const Text('Revisar'),
                ),
              ),
            ),
            const Divider(),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Reportes pendientes',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              ),
            ),
            StreamBuilder(
              stream: _repository.watchPendingReports(),
              builder: (context, reports) {
                if (reports.hasError) {
                  return const ListTile(
                    title: Text('No se pudieron cargar los reportes.'),
                  );
                }
                if (!reports.hasData) return const LinearProgressIndicator();
                if (reports.data!.isEmpty) {
                  return const ListTile(
                    title: Text('No hay reportes pendientes.'),
                  );
                }
                return Column(
                  children: reports.data!
                      .map(
                        (report) => ListTile(
                          title: Text(
                            '${report.data()['motivo'] ?? 'Reporte'}',
                          ),
                          subtitle: Text(
                            'Anuncio: ${report.data()['listingId'] ?? ''}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Resolver y retirar anuncio',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              try {
                                await _repository.resolveReport(
                                  report.id,
                                  '${report.data()['listingId']}',
                                );
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('No se pudo retirar: $e'),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

Future<void> _openReview(
  BuildContext context,
  String id,
  Map<String, dynamic> listing,
) async {
  try {
    final evidence = await _repository.getProof(id);
    if (!context.mounted) return;
    if (evidence == null) {
      _actionError(context, 'No se encontró el comprobante.');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) =>
          _ReviewDialog(id: id, listing: listing, evidence: evidence),
    );
  } on FirebaseException {
    if (context.mounted) {
      _actionError(context, 'No se pudo abrir el comprobante.');
    }
  }
}

class _ReviewDialog extends StatefulWidget {
  const _ReviewDialog({
    required this.id,
    required this.listing,
    required this.evidence,
  });
  final String id;
  final Map<String, dynamic> listing;
  final Map<String, dynamic> evidence;

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  String _reason = '';
  bool _busy = false;

  Future<void> _decide(String status) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _repository.moderateListing(
        widget.id,
        status,
        _reason,
        proofVersion: widget.evidence['actualizadoEn'] as Timestamp?,
      );
      if (mounted) Navigator.of(context).pop();
    } on Exception {
      if (mounted) {
        _actionError(
          context,
          'No se pudo guardar la decisión. Revisa si el anuncio sigue pendiente.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ad = widget.listing;
    final proof = widget.evidence;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(ad['titulo'] as String),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 480,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ad['descripcion'] as String? ?? ''),
                Text(
                  "${ad['categoria']} · ${ad['estadoEquipo']} · Bs ${ad['precio']}",
                ),
                Text("${ad['ubicacion']}"),
                if (decodeListingPhoto(ad['imagenURL']) case final photo?)
                  Image.memory(photo, height: 150),
                const Divider(),
                const Text('Comprobante privado'),
                if (proof['comprobante'] case final String value
                    when value.isNotEmpty)
                  SelectableText(value),
                if (decodeListingPhoto(proof['fotoComprobante'])
                    case final photo?)
                  InteractiveViewer(
                    child: Image.memory(photo, fit: BoxFit.contain),
                  ),
                for (final field in {'serial': 'Serie', 'imei': 'IMEI'}.entries)
                  if (proof[field.key] case final String value
                      when value.isNotEmpty)
                    SelectableText('${field.value}: $value'),
                TextField(
                  enabled: !_busy,
                  maxLength: 500,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Motivo privado para la corrección o el rechazo',
                  ),
                  onChanged: (value) => setState(() => _reason = value.trim()),
                ),
                if (_busy) const LinearProgressIndicator(),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
          TextButton(
            onPressed: _busy || _reason.isEmpty
                ? null
                : () => _decide('rejected'),
            child: const Text('Rechazar'),
          ),
          TextButton(
            onPressed: _busy || _reason.isEmpty
                ? null
                : () => _decide('correctionRequested'),
            child: const Text('Solicitar corrección'),
          ),
          FilledButton(
            onPressed: _busy ? null : () => _decide('approved'),
            child: const Text('Aprobar'),
          ),
        ],
      ),
    );
  }
}

// Kept as a lightweight test harness for the catalog widget.
class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    required this.publishedAds,
    required this.submissionPage,
  });
  final Stream<List<Map<String, dynamic>>> publishedAds;
  final WidgetBuilder submissionPage;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ReUsa Cocha',
    home: Scaffold(
      appBar: AppBar(title: const Text('ReUsa Cocha')),
      body: StreamBuilder<List<Map<String, dynamic>>>(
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
          return LayoutBuilder(
            builder: (context, constraints) => GridView.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: (constraints.maxWidth / 280).floor().clamp(
                  1,
                  5,
                ),
                mainAxisExtent: 300,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
              ),
              itemCount: ads.length,
              itemBuilder: (_, i) => _ListingCard(listing: ads[i]),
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
