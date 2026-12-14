import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import 'firebase_connection.dart';
import 'listing.dart';
import 'listing_account.dart';
import 'listing_photo.dart';
import 'listing_report_page.dart';
import 'marketplace_access.dart';
import 'marketplace_chat.dart';
import 'marketplace_map.dart';
import 'marketplace_purchases.dart';
import 'marketplace_theme.dart';
import 'profile_settings_page.dart';
import 'superuser_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeFirebase();
  final ads = firestore.collection('listings');
  runApp(
    MyApp(
      publishedAds: ads
          .where(
            'estado',
            whereIn: [ListingStatus.approved.name, ListingStatus.sold.name],
          )
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map((doc) => {...doc.data(), 'id': doc.id})
                .toList(),
          ),
      submissionPage: (_) => const ListingAccount(newListing: true),
      accountPage: (_) => const ListingAccount(),
      profilePage: (_) => MarketplaceAccess(
        builder: (_, user, _) =>
            ProfileSettingsPage(uid: user.uid, email: user.email ?? ''),
      ),
      reportPage: (_, listing) => MarketplaceAccess(
        builder: (_, user, _) =>
            ListingReportPage(uid: user.uid, listing: listing),
      ),
      purchasePage: (_, listing) => MarketplaceAccess(
        builder: (_, user, _) =>
            PurchaseRequestPage(uid: user.uid, listingId: listing.id),
      ),
      messagePage: (_, listing) => MarketplaceAccess(
        builder: (_, user, _) => user.uid == listing.sellerId
            ? MarketplaceConversationsPage(
                uid: user.uid,
                filterListingId: listing.id,
              )
            : MarketplaceChatPage(uid: user.uid, listing: listing),
      ),
    ),
  );
}

typedef _SessionRole = ({User? user, bool isSuperUser});

class _SessionRoleScope extends InheritedWidget {
  const _SessionRoleScope({required this.session, required super.child});

  final _SessionRole session;

  static _SessionRole of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SessionRoleScope>()?.session ??
      (user: null, isSuperUser: false);

  @override
  bool updateShouldNotify(_SessionRoleScope oldWidget) =>
      oldWidget.session.user?.uid != session.user?.uid ||
      oldWidget.session.isSuperUser != session.isSuperUser;
}

class _SessionRoleGate extends StatefulWidget {
  const _SessionRoleGate({required this.child, this.superUserOverride = false});

  final Widget child;
  final bool superUserOverride;

  @override
  State<_SessionRoleGate> createState() => _SessionRoleGateState();
}

class _SessionRoleGateState extends State<_SessionRoleGate> {
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _roleSubscription;
  User? _user;
  bool _isDocSuperUser = false;
  bool _isClaimSuperUser = false;
  String? _resolvedUid;

  @override
  void initState() {
    super.initState();
    final currentAuth = maybeAuth;
    if (currentAuth == null || maybeFirestore == null) return;
    _onUserChanged(currentAuth.currentUser, notify: false);
    _authSubscription = currentAuth.idTokenChanges().listen(_onUserChanged);
  }

  void _onUserChanged(User? user, {bool notify = true}) {
    final signedUser = user == null || user.isAnonymous ? null : user;
    final nextUid = signedUser?.uid;
    if (nextUid != _resolvedUid) {
      _roleSubscription?.cancel();
      _roleSubscription = null;
      _resolvedUid = nextUid;
      _isDocSuperUser = false;
      _isClaimSuperUser = false;
      if (signedUser != null && maybeFirestore != null) {
        _roleSubscription = maybeFirestore!
            .collection('roles')
            .doc(signedUser.uid)
            .snapshots()
            .listen(
              (snapshot) {
                final role = snapshot.data()?['role'];
                final nextDocSuper =
                    role is String &&
                    role.trim().toLowerCase() == 'superusuario';
                if (mounted && nextDocSuper != _isDocSuperUser) {
                  setState(() => _isDocSuperUser = nextDocSuper);
                }
              },
              onError: (_) {
                if (mounted && _isDocSuperUser) {
                  setState(() => _isDocSuperUser = false);
                }
              },
            );
        unawaited(_loadClaimRole(signedUser));
      }
    } else if (signedUser != null) {
      unawaited(_loadClaimRole(signedUser));
    }
    if (notify && mounted) {
      setState(() => _user = signedUser);
    } else {
      _user = signedUser;
    }
  }

  Future<void> _loadClaimRole(User user) async {
    try {
      final token = await user.getIdTokenResult();
      if (!mounted || _resolvedUid != user.uid) return;
      final claims = token.claims;
      final claimRole = claims?['role'];
      final nextClaimSuper =
          (claimRole is String &&
              claimRole.trim().toLowerCase() == 'superusuario') ||
          (claims?.containsKey('role') == false && claims?['moderator'] == true);
      if (nextClaimSuper != _isClaimSuperUser) {
        setState(() => _isClaimSuperUser = nextClaimSuper);
      }
    } catch (_) {
      if (mounted && _resolvedUid == user.uid && _isClaimSuperUser) {
        setState(() => _isClaimSuperUser = false);
      }
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _roleSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _SessionRoleScope(
    session: (
      user: _user,
      isSuperUser:
          widget.superUserOverride ||
          (_user != null && (_isDocSuperUser || _isClaimSuperUser)),
    ),
    child: widget.child,
  );
}

class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    required this.publishedAds,
    required this.submissionPage,
    this.accountPage,
    this.profilePage,
    this.reportPage,
    this.purchasePage,
    this.messagePage,
    this.superUserOverride = false,
  });

  final Stream<List<Map<String, dynamic>>> publishedAds;
  final WidgetBuilder submissionPage;
  final WidgetBuilder? accountPage;
  final WidgetBuilder? profilePage;
  final Widget Function(BuildContext, Listing)? reportPage;
  final Widget Function(BuildContext, Listing)? purchasePage;
  final Widget Function(BuildContext, Listing)? messagePage;
  final bool superUserOverride;

  @override
  Widget build(BuildContext context) {
    const title = 'ReUsa Cocha';
    return _SessionRoleGate(
      superUserOverride: superUserOverride,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: title,
        theme: marketplaceTheme(),
        home: _HomePage(
          title: title,
          publishedAds: publishedAds,
          submissionPage: submissionPage,
          superUserOverride: superUserOverride,
          accountPage: accountPage,
          profilePage: profilePage,
          reportPage: reportPage,
          purchasePage: purchasePage,
          messagePage: messagePage,
        ),
      ),
    );
  }
}

class _HomePage extends StatelessWidget {
  const _HomePage({
    required this.title,
    required this.publishedAds,
    required this.submissionPage,
    required this.superUserOverride,
    this.accountPage,
    this.profilePage,
    this.reportPage,
    this.purchasePage,
    this.messagePage,
  });

  final String title;
  final Stream<List<Map<String, dynamic>>> publishedAds;
  final WidgetBuilder submissionPage;
  final bool superUserOverride;
  final WidgetBuilder? accountPage;
  final WidgetBuilder? profilePage;
  final Widget Function(BuildContext, Listing)? reportPage;
  final Widget Function(BuildContext, Listing)? purchasePage;
  final Widget Function(BuildContext, Listing)? messagePage;

  @override
  Widget build(BuildContext context) {
    final session = _SessionRoleScope.of(context);
    final user = session.user;
    if (session.isSuperUser) {
      if (superUserOverride || maybeFirestore == null) {
        return SuperuserPage(
          uid: user?.uid ?? 'superadmin-test',
          showAsHome: true,
        );
      }
      return MarketplaceAccess(
        builder: (_, signedInUser, hasSuperAccess) => hasSuperAccess
            ? SuperuserPage(uid: signedInUser.uid, showAsHome: true)
            : Scaffold(
                appBar: AppBar(title: const Text('SuperAdmin')),
                body: const MarketplaceNotice(
                  title: 'Esta cuenta no tiene acceso al panel',
                  icon: Icons.lock_outline,
                ),
              ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 560;
        return Scaffold(
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [marketplaceEvergreen, marketplaceTeal],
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
                Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
              ],
            ),
            actions: [
              if (accountPage case final page?)
                if (wide || user == null)
                  TextButton.icon(
                    onPressed: () => Navigator.of(
                      context,
                    ).push<void>(MaterialPageRoute(builder: page)),
                    icon: const Icon(Icons.inventory_2_outlined, size: 19),
                    label: const Text('Mis anuncios'),
                  )
                else
                  IconButton(
                    tooltip: 'Mis anuncios',
                    onPressed: () => Navigator.of(
                      context,
                    ).push<void>(MaterialPageRoute(builder: page)),
                    icon: const Icon(Icons.inventory_2_outlined),
                  ),
              if (user != null) _UserNotificationsBell(uid: user.uid),
              if (profilePage ?? accountPage case final target?)
                Padding(
                  padding: const EdgeInsets.only(right: 10, left: 4),
                  child: Tooltip(
                    message: user == null
                        ? 'Iniciar sesión / Mi perfil'
                        : 'Mi perfil y ubicación',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(
                        context,
                      ).push<void>(MaterialPageRoute(builder: target)),
                      child: CircleAvatar(
                        radius: 19,
                        backgroundColor: marketplaceTeal.withValues(alpha: .14),
                        foregroundColor: marketplaceEvergreen,
                        child: const Icon(Icons.person_rounded, size: 22),
                      ),
                    ),
                  ),
                )
              else
                const SizedBox(width: 8),
            ],
          ),
          body: _Catalog(
            publishedAds: publishedAds,
            reportPage: reportPage,
            purchasePage: purchasePage,
            messagePage: messagePage,
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.of(
              context,
            ).push<void>(MaterialPageRoute(builder: submissionPage)),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Publicar'),
          ),
        );
      },
    );
  }
}

class _UserNotificationsBell extends StatelessWidget {
  const _UserNotificationsBell({required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context) {
    final db = maybeFirestore;
    if (db == null) return const SizedBox.shrink();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('listings')
          .where('propietarioUid', isEqualTo: uid)
          .snapshots(),
      builder: (context, snapshot) {
        final alerts =
            snapshot.data?.docs.where((doc) {
              final status = doc.data()['estado'];
              return status == ListingStatus.correctionsRequested.name ||
                  status == ListingStatus.rejected.name ||
                  status == ListingStatus.removed.name;
            }).length ??
            0;
        return IconButton(
          tooltip: alerts > 0
              ? 'Notificaciones ($alerts)'
              : 'Notificaciones',
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => MarketplaceAccess(
                builder: (_, signedInUser, _) =>
                    UserNotificationsPage(uid: signedInUser.uid),
              ),
            ),
          ),
          icon: Badge(
            isLabelVisible: alerts > 0,
            label: Text('$alerts'),
            child: const Icon(Icons.notifications_outlined),
          ),
        );
      },
    );
  }
}

typedef _Filters = ({
  String? department,
  String? category,
  int? minPrice,
  int? maxPrice,
  double? radiusKm,
  double? latitude,
  double? longitude,
});

const _noFilters = (
  department: null,
  category: null,
  minPrice: null,
  maxPrice: null,
  radiusKm: null,
  latitude: null,
  longitude: null,
);

String _searchable(String text) => text
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll(RegExp('[úü]'), 'u');

class _Catalog extends StatefulWidget {
  const _Catalog({
    required this.publishedAds,
    this.reportPage,
    this.purchasePage,
    this.messagePage,
  });

  final Stream<List<Map<String, dynamic>>> publishedAds;
  final Widget Function(BuildContext, Listing)? reportPage;
  final Widget Function(BuildContext, Listing)? purchasePage;
  final Widget Function(BuildContext, Listing)? messagePage;

  @override
  State<_Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<_Catalog> {
  final _searchController = TextEditingController();
  String _query = '';
  _Filters _filters = (
    department: 'Cochabamba',
    category: null,
    minPrice: null,
    maxPrice: null,
    radiusKm: null,
    latitude: null,
    longitude: null,
  );
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
      _profileSubscription;

  @override
  void initState() {
    super.initState();
    _authSubscription = maybeAuth?.userChanges().listen(_watchPreferences);
  }

  void _watchPreferences(User? user) {
    _profileSubscription?.cancel();
    final db = maybeFirestore;
    if (db == null || user == null || user.isAnonymous) return;
    _profileSubscription = db
        .collection('usuarios')
        .doc(user.uid)
        .snapshots()
        .listen((snapshot) {
          final data = snapshot.data();
          if (!mounted || data == null) return;
          setState(() {
            _filters = (
              department: data['departamento'] is String
                  ? data['departamento'] as String
                  : 'Cochabamba',
              category: _filters.category,
              minPrice: _filters.minPrice,
              maxPrice: _filters.maxPrice,
              radiusKm: (data['radioBusquedaKm'] as num?)?.toDouble(),
              latitude: (data['busquedaLatitud'] as num?)?.toDouble(),
              longitude: (data['busquedaLongitud'] as num?)?.toDouble(),
            );
          });
        });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _authSubscription?.cancel();
    _profileSubscription?.cancel();
    super.dispose();
  }

  LatLng get _referenceCenter {
    if (_filters.latitude != null && _filters.longitude != null) {
      return LatLng(_filters.latitude!, _filters.longitude!);
    }
    return bolivianDepartmentCenters[_filters.department] ?? cochabambaCenter;
  }

  double? _distanceTo(Listing listing) {
    if (listing.latitude == null || listing.longitude == null) return null;
    return calculateDistanceKm(
      _referenceCenter,
      LatLng(listing.latitude!, listing.longitude!),
    );
  }

  bool _matches(Listing listing) {
    final category = _filters.category;
    final minPrice = _filters.minPrice;
    final maxPrice = _filters.maxPrice;
    final price = listing.priceInCents;
    if (category != null && listing.category != category) return false;
    if (_filters.department != null &&
        (listing.department ?? 'Cochabamba') != _filters.department) {
      return false;
    }
    if (minPrice != null && (price == null || price < minPrice)) return false;
    if (maxPrice != null && (price == null || price > maxPrice)) return false;
    if (_filters.radiusKm case final radius?) {
      final km = _distanceTo(listing);
      if (km == null || km > radius) return false;
    }
    if (_query.isEmpty) return true;
    final fields = _searchable(
      [
        listing.title,
        listing.description,
        ?listing.brand,
        ?listing.model,
        ?listing.category,
        ?listing.location,
        ?listing.department,
      ].join(' '),
    );
    return _query.split(RegExp(r'\s+')).every(fields.contains);
  }

  Future<void> _editFilters() async {
    final filters = await showDialog<_Filters>(
      context: context,
      builder: (_) => _FilterDialog(filters: _filters),
    );
    if (mounted && filters != null) setState(() => _filters = filters);
  }

  Future<void> _openMap(List<Listing> allListings) async {
    final result = await Navigator.of(context).push<MapFilterResult>(
      MaterialPageRoute(
        builder: (_) => MarketplaceMapPage(
          markers: [
            for (final listing in allListings)
              if (listing.latitude case final latitude?)
                if (listing.longitude case final longitude?)
                  ListingMapMarker(listing, latitude, longitude),
          ],
          initialLatitude: _filters.latitude,
          initialLongitude: _filters.longitude,
          initialRadiusKm: _filters.radiusKm,
          initialDepartment: _filters.department,
          onListingTap: (listing) => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => _ListingDetails(
                listing: listing,
                distanceKm: _distanceTo(listing),
                reportPage: widget.reportPage,
                purchasePage: widget.purchasePage,
                messagePage: widget.messagePage,
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _filters = (
        department: result.department,
        category: _filters.category,
        minPrice: _filters.minPrice,
        maxPrice: _filters.maxPrice,
        radiusKm: result.radiusKm,
        latitude: result.latitude,
        longitude: result.longitude,
      );
    });
  }

  bool get _hasCustomFilters =>
      _filters.department != 'Cochabamba' ||
      _filters.category != null ||
      _filters.minPrice != null ||
      _filters.maxPrice != null ||
      _filters.radiusKm != null;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1240),
      child: LayoutBuilder(
        builder: (context, constraints) => StreamBuilder(
          stream: widget.publishedAds,
          builder: (context, snapshot) {
            final ads = snapshot.data ?? [];
            final allListings = [
              for (final ad in ads)
                Listing(ad['id'] is String ? ad['id'] as String : '', ad),
            ];
            final listings = allListings.where(_matches).toList()
              ..sort(
                (a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
                  a.createdAt?.millisecondsSinceEpoch ?? 0,
                ),
              );
            return CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  sliver: SliverToBoxAdapter(
                    child: AnimatedEntrance(
                      child: _CatalogHero(
                        wide: constraints.maxWidth >= 640,
                        department: _filters.department,
                        radiusKm: _filters.radiusKm,
                      ),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  sliver: SliverToBoxAdapter(
                    child: _searchControls(allListings),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  sliver: SliverToBoxAdapter(child: _quickFilterBar()),
                ),
                if (listings.isNotEmpty && !snapshot.hasError) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Equipos publicados',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 220),
                            transitionBuilder: (child, anim) => ScaleTransition(
                              scale: anim,
                              child: FadeTransition(opacity: anim, child: child),
                            ),
                            child: Container(
                              key: ValueKey(listings.length),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    marketplaceTeal.withValues(alpha: .14),
                                    marketplaceIndigo.withValues(alpha: .1),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: marketplaceTeal.withValues(alpha: .25),
                                ),
                              ),
                              child: Text(
                                '${listings.length} ${listings.length == 1 ? 'resultado' : 'resultados'}',
                                style: const TextStyle(
                                  color: marketplaceEvergreen,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: ((constraints.maxWidth - 32) / 270)
                            .floor()
                            .clamp(1, 4),
                        mainAxisExtent: 358,
                        mainAxisSpacing: 16,
                        crossAxisSpacing: 16,
                      ),
                      itemCount: listings.length,
                      itemBuilder: (context, index) => AnimatedEntrance(
                        index: index,
                        child: _ListingCard(
                          listing: listings[index],
                          distanceKm: _distanceTo(listings[index]),
                          reportPage: widget.reportPage,
                          purchasePage: widget.purchasePage,
                          messagePage: widget.messagePage,
                        ),
                      ),
                    ),
                  ),
                ] else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                    sliver: SliverToBoxAdapter(
                      child: _catalogNotice(snapshot, ads.isEmpty),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _searchControls(List<Listing> allListings) => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 220, maxWidth: 680),
        child: SizedBox(
          width: double.infinity,
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              labelText: 'Buscar equipos',
              hintText: 'Ej. celular, taladro, laptop...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpiar búsqueda',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close),
                    ),
            ),
            onChanged: (value) =>
                setState(() => _query = _searchable(value.trim())),
          ),
        ),
      ),
      FilledButton.tonalIcon(
        onPressed: () => _openMap(allListings),
        icon: const Icon(Icons.map_outlined),
        label: Text(
          _filters.radiusKm == null
              ? 'Mapa'
              : 'Mapa · ${_filters.radiusKm!.toInt()} km',
        ),
      ),
      OutlinedButton.icon(
        onPressed: _editFilters,
        icon: Badge(
          isLabelVisible: _hasCustomFilters,
          child: const Icon(Icons.tune_rounded),
        ),
        label: const Text('Filtros'),
      ),
    ],
  );

  Widget _quickFilterBar() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        ActionChip(
          avatar: const Icon(Icons.location_on_outlined, size: 16),
          label: Text(_filters.department ?? 'Todo Bolivia'),
          onPressed: _editFilters,
        ),
        const SizedBox(width: 8),
        ChoiceChip(
          label: const Text('Todas'),
          selected: _filters.category == null,
          onSelected: (_) => setState(
            () => _filters = (
              department: _filters.department,
              category: null,
              minPrice: _filters.minPrice,
              maxPrice: _filters.maxPrice,
              radiusKm: _filters.radiusKm,
              latitude: _filters.latitude,
              longitude: _filters.longitude,
            ),
          ),
        ),
        for (final category in categories) ...[
          const SizedBox(width: 6),
          ChoiceChip(
            avatar: Icon(
              categoryStyle(category).$1,
              size: 16,
              color: _filters.category == category
                  ? marketplaceEvergreen
                  : categoryStyle(category).$2,
            ),
            label: Text(category),
            selected: _filters.category == category,
            selectedColor: categoryStyle(category).$2.withValues(alpha: .16),
            onSelected: (selected) => setState(
              () => _filters = (
                department: _filters.department,
                category: selected ? category : null,
                minPrice: _filters.minPrice,
                maxPrice: _filters.maxPrice,
                radiusKm: _filters.radiusKm,
                latitude: _filters.latitude,
                longitude: _filters.longitude,
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _catalogNotice(
    AsyncSnapshot<List<Map<String, dynamic>>> snapshot,
    bool isEmpty,
  ) {
    if (snapshot.hasError) {
      return const MarketplaceNotice(
        title: 'No se pudieron cargar los anuncios',
        description: 'Comprueba la conexión con Firebase.',
        icon: Icons.cloud_off_outlined,
      );
    }
    if (!snapshot.hasData) {
      return const MarketplaceNotice(title: 'Cargando equipos', loading: true);
    }
    return MarketplaceNotice(
      title: isEmpty
          ? 'Aún no hay equipos publicados'
          : 'No hay equipos que coincidan con la búsqueda.',
      description: isEmpty
          ? 'Los anuncios aparecen aquí después de su aprobación.'
          : 'Prueba ampliar el rango en el mapa, cambiar de departamento o quitar filtros.',
      icon: isEmpty ? Icons.inventory_2_outlined : Icons.search_off_outlined,
      actions: [
        if (!isEmpty && (_hasCustomFilters || _query.isNotEmpty))
          OutlinedButton.icon(
            onPressed: () {
              _searchController.clear();
              setState(() {
                _query = '';
                _filters = _noFilters;
              });
            },
            icon: const Icon(Icons.filter_alt_off_outlined),
            label: const Text('Ver todo Bolivia'),
          ),
      ],
    );
  }
}

class _CatalogHero extends StatelessWidget {
  const _CatalogHero({
    required this.wide,
    required this.department,
    required this.radiusKm,
  });

  final bool wide;
  final String? department;
  final double? radiusKm;

  @override
  Widget build(BuildContext context) {
    final typography = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final locationLabel = department == null
        ? 'Todo Bolivia'
        : radiusKm == null
        ? department!
        : '$department · ${radiusKm!.toInt()} km';
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: Container(
        constraints: BoxConstraints(minHeight: wide ? 220 : 178),
        decoration: BoxDecoration(
          color: marketplaceEvergreen,
          boxShadow: [
            BoxShadow(
              color: marketplaceEvergreen.withValues(alpha: .22),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            Positioned.fill(
              child: Image.asset(
                'assets/catalogo-portada.jpg',
                fit: BoxFit.cover,
                alignment: Alignment.centerRight,
                excludeFromSemantics: true,
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      marketplaceEvergreen,
                      const Color(0xEC047857),
                      const Color(0x664F46E5),
                    ],
                    stops: [0, wide ? 0.5 : 0.56, 1],
                  ),
                ),
              ),
            ),
            Positioned(
              left: -30,
              bottom: -40,
              child: Container(
                width: 155,
                height: 155,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: marketplaceMint.withValues(alpha: .18),
                ),
              ),
            ),
            Positioned(
              right: 26,
              top: -28,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: marketplaceIndigo.withValues(alpha: .22),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(wide ? 32 : 20),
              child: FractionallySizedBox(
                widthFactor: wide ? 0.68 : (scale > 1.2 ? 1 : 0.94),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .18),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .24),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.location_on_rounded,
                                color: Color(0xFFA7F3D0),
                                size: 15,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                locationLabel,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (wide)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: marketplaceAmber.withValues(alpha: .9),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.eco_rounded,
                                  color: Colors.white,
                                  size: 14,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Economía circular',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Equipos verificados de segunda mano',
                      style:
                          (wide
                                  ? typography.headlineMedium
                                  : typography.headlineSmall)
                              ?.copyWith(
                                color: Colors.white,
                                shadows: const [
                                  Shadow(
                                    color: marketplaceEvergreen,
                                    blurRadius: 12,
                                  ),
                                ],
                              ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Compra seguro, conversa con vendedores y ubica productos en el mapa.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        shadows: [
                          Shadow(color: marketplaceEvergreen, blurRadius: 10),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterDialog extends StatefulWidget {
  const _FilterDialog({required this.filters});

  final _Filters filters;

  @override
  State<_FilterDialog> createState() => _FilterDialogState();
}

class _FilterDialogState extends State<_FilterDialog> {
  final _form = GlobalKey<FormState>();
  late var _department = widget.filters.department;
  late var _category = widget.filters.category;
  late var _minimum = _priceText(widget.filters.minPrice);
  late var _maximum = _priceText(widget.filters.maxPrice);
  late var _radius = widget.filters.radiusKm;
  late var _latitude = widget.filters.latitude;
  late var _longitude = widget.filters.longitude;

  String _priceText(int? price) => price == null ? '' : formatPrice(price);

  int? _price(String value) =>
      RegExp(r'^0+(?:[.,]0{1,2})?$').hasMatch(value.trim())
      ? 0
      : parsePrice(value);

  Future<void> _pickCenter() async {
    final picked = await Navigator.of(context).push<MapLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          initialLatitude:
              _latitude ?? bolivianDepartmentCenters[_department]?.latitude,
          initialLongitude:
              _longitude ?? bolivianDepartmentCenters[_department]?.longitude,
          initialZone: 'Centro de búsqueda',
        ),
      ),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _latitude = picked.latitude;
      _longitude = picked.longitude;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Filtrar equipos'),
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _department ?? '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Departamento'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Todo Bolivia')),
                for (final department in bolivianDepartments)
                  DropdownMenuItem(value: department, child: Text(department)),
              ],
              onChanged: (value) => setState(() {
                _department = value == '' ? null : value;
                if (_department != null) {
                  final center = bolivianDepartmentCenters[_department];
                  _latitude = center?.latitude;
                  _longitude = center?.longitude;
                }
              }),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _category ?? '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Todas')),
                for (final category in categories)
                  DropdownMenuItem(value: category, child: Text(category)),
              ],
              onChanged: (value) => _category = value == '' ? null : value,
            ),
            const SizedBox(height: 10),
            TextFormField(
              initialValue: _minimum,
              decoration: const InputDecoration(
                labelText: 'Precio mínimo (Bs)',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (value) => _minimum = value,
              validator: (value) =>
                  value!.trim().isEmpty || _price(value) != null
                  ? null
                  : 'Introduce un precio válido.',
            ),
            const SizedBox(height: 10),
            TextFormField(
              initialValue: _maximum,
              decoration: const InputDecoration(
                labelText: 'Precio máximo (Bs)',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (value) => _maximum = value,
              validator: (value) {
                if (value!.trim().isEmpty) return null;
                final max = _price(value);
                if (max == null) return 'Introduce un precio válido.';
                final min = _price(_minimum);
                return min != null && max < min
                    ? 'El máximo debe ser mayor o igual al mínimo.'
                    : null;
              },
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Distancia desde el mapa',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final radius in <double?>[null, 5, 10, 25, 50, 100])
                  ChoiceChip(
                    label: Text(
                      radius == null ? 'Sin límite' : '${radius.toInt()} km',
                    ),
                    selected: _radius == radius,
                    onSelected: (_) => setState(() => _radius = radius),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _pickCenter,
              icon: const Icon(Icons.place_outlined),
              label: Text(
                _latitude == null
                    ? 'Elegir centro del mapa'
                    : 'Cambiar centro del mapa',
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(_noFilters),
        child: const Text('Quitar filtros'),
      ),
      FilledButton(
        onPressed: () {
          if (!_form.currentState!.validate()) return;
          Navigator.of(context).pop((
            department: _department,
            category: _category,
            minPrice: _price(_minimum),
            maxPrice: _price(_maximum),
            radiusKm: _radius,
            latitude: _latitude,
            longitude: _longitude,
          ));
        },
        child: const Text('Aplicar'),
      ),
    ],
  );
}

class _ListingCard extends StatelessWidget {
  const _ListingCard({
    required this.listing,
    this.distanceKm,
    this.reportPage,
    this.purchasePage,
    this.messagePage,
  });

  final Listing listing;
  final double? distanceKm;
  final Widget Function(BuildContext, Listing)? reportPage;
  final Widget Function(BuildContext, Listing)? purchasePage;
  final Widget Function(BuildContext, Listing)? messagePage;

  @override
  Widget build(BuildContext context) {
    final photo = decodeListingPhoto(listing.imageUrl);
    final price = listing.priceInCents;
    final isSold = listing.status == ListingStatus.sold;
    final locationParts = [
      if (listing.location?.isNotEmpty == true) listing.location!,
      if (listing.department?.isNotEmpty == true) listing.department!,
    ];
    final (_, catColor) = categoryStyle(listing.category);
    final photoWidget = photo == null
        ? Container(
            color: catColor.withValues(alpha: .1),
            child: Icon(
              categoryStyle(listing.category).$1,
              size: 46,
              color: catColor,
            ),
          )
        : ColorFiltered(
            colorFilter: isSold
                ? const ColorFilter.mode(Color(0x66000000), BlendMode.darken)
                : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
            child: Image.memory(
              photo,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
            ),
          );
    return HoverScaleCard(
      glowColor: isSold ? marketplaceCrimson : catColor,
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => _ListingDetails(
            listing: listing,
            distanceKm: distanceKm,
            reportPage: reportPage,
            purchasePage: purchasePage,
            messagePage: messagePage,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                listing.id.isNotEmpty
                    ? Hero(
                        tag: 'listing-photo-${listing.id}',
                        child: photoWidget,
                      )
                    : photoWidget,
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: .36),
                        ],
                        stops: const [0.55, 1.0],
                      ),
                    ),
                  ),
                ),
                if (listing.condition case final condition?)
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .78),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        condition,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                if (listing.category case final category? when !isSold)
                  Positioned(
                    bottom: 8,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: catColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        category,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  if (isSold)
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: marketplaceCrimson,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: .25),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.sell_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Vendido',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (price != null)
                    Text(
                      'Bs ${formatPrice(price)}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: isSold
                            ? const Color(0xFF475569)
                            : const Color(0xFF006957),
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        decoration: isSold ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  const SizedBox(height: 3),
                  Text(
                    listing.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: marketplaceInk,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    listing.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF1E3A32),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (locationParts.isNotEmpty || distanceKm != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.place_outlined,
                          size: 14,
                          color: marketplaceTeal,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            [
                              if (locationParts.isNotEmpty)
                                locationParts.join(', '),
                              if (distanceKm != null)
                                '${distanceKm!.toStringAsFixed(1)} km · ${proximityTag(distanceKm!)}',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: const Color(0xFF17332B),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
    );
  }
}

void _pushSuperAdminPanel(BuildContext context, {String? listingId}) {
  Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => MarketplaceAccess(
        builder: (_, user, isSuperUser) => isSuperUser
            ? SuperuserPage(uid: user.uid, initialListingId: listingId)
            : Scaffold(
                appBar: AppBar(title: const Text('SuperAdmin')),
                body: const MarketplaceNotice(
                  title: 'Esta cuenta no tiene acceso al panel',
                  icon: Icons.lock_outline,
                ),
              ),
      ),
    ),
  );
}

class _ListingDetails extends StatelessWidget {
  const _ListingDetails({
    required this.listing,
    this.distanceKm,
    this.reportPage,
    this.purchasePage,
    this.messagePage,
  });

  final Listing listing;
  final double? distanceKm;
  final Widget Function(BuildContext, Listing)? reportPage;
  final Widget Function(BuildContext, Listing)? purchasePage;
  final Widget Function(BuildContext, Listing)? messagePage;

  @override
  Widget build(BuildContext context) {
    final db = maybeFirestore;
    if (db == null || listing.id.isEmpty) {
      return _buildDetails(context, listing);
    }
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: db.collection('listings').doc(listing.id).snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        final current = data == null ? listing : Listing(listing.id, data);
        return _buildDetails(context, current);
      },
    );
  }

  Widget _buildDetails(BuildContext context, Listing current) {
    final superUserMode = _SessionRoleScope.of(context).isSuperUser;
    final photo = decodeListingPhoto(current.imageUrl);
    final price = current.priceInCents;
    final hasSeller =
        current.id.isNotEmpty && current.sellerId?.isNotEmpty == true;
    final isSold = current.status == ListingStatus.sold;
    final theme = Theme.of(context).textTheme;
    final viewerUid = maybeAuth?.currentUser?.uid;
    final isOwn = viewerUid != null && viewerUid == current.sellerId;

    return Scaffold(
      appBar: AppBar(title: const Text('Detalle del equipo')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (photo != null)
                AnimatedEntrance(
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (context) => Dialog.fullscreen(
                          child: Scaffold(
                            appBar: AppBar(
                              leading: IconButton(
                                onPressed: () => Navigator.of(context).pop(),
                                icon: const Icon(Icons.close),
                                tooltip: 'Cerrar foto',
                              ),
                              title: Text(current.title),
                            ),
                            body: Center(
                              child: InteractiveViewer(
                                maxScale: 5,
                                child: Image.memory(
                                  photo,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          Container(
                            width: double.infinity,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Color(0xFFE7F4EE), Color(0xFFEDF2FE)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                            child: current.id.isNotEmpty
                                ? Hero(
                                    tag: 'listing-photo-${current.id}',
                                    child: Image.memory(
                                      photo,
                                      height: 320,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) =>
                                          const SizedBox.shrink(),
                                    ),
                                  )
                                : Image.memory(
                                    photo,
                                    height: 320,
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, _, _) =>
                                        const SizedBox.shrink(),
                                  ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: .6),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.zoom_in_rounded,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Ampliar',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              AnimatedEntrance(
                index: 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Chip(
                          avatar: Icon(
                            isSold
                                ? Icons.sell_rounded
                                : Icons.verified_outlined,
                            size: 18,
                            color: isSold ? marketplaceCrimson : marketplaceTeal,
                          ),
                          label: Text(isSold ? 'Vendido' : 'Disponible'),
                        ),
                        if (distanceKm != null)
                          Chip(
                            avatar: const Icon(
                              Icons.near_me_outlined,
                              size: 17,
                            ),
                            label: Text(
                              '${distanceKm!.toStringAsFixed(1)} km · ${proximityTag(distanceKm!)}',
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(current.title, style: theme.headlineSmall),
                    if (price != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Bs ${formatPrice(price)}',
                        style: theme.headlineSmall?.copyWith(
                          color: isSold ? Colors.grey.shade600 : marketplaceTeal,
                          decoration:
                              isSold ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              AnimatedEntrance(
                index: 2,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Especificaciones', style: theme.titleMedium),
                        const SizedBox(height: 10),
                        if (current.category case final category?)
                          _SpecRow(
                            icon: categoryStyle(category).$1,
                            color: categoryStyle(category).$2,
                            text: 'Categoría · $category',
                          ),
                        if (current.condition case final condition?)
                          _SpecRow(
                            icon: Icons.verified_outlined,
                            color: marketplaceTeal,
                            text: 'Estado · $condition',
                          ),
                        if (current.location case final location?)
                          _SpecRow(
                            icon: Icons.place_outlined,
                            color: marketplaceIndigo,
                            text: 'Zona · $location',
                          ),
                        if (current.department case final department?)
                          _SpecRow(
                            icon: Icons.map_outlined,
                            color: marketplaceAmber,
                            text: 'Departamento · $department',
                          ),
                        if (current.brand case final brand?)
                          _SpecRow(
                            icon: Icons.sell_outlined,
                            color: marketplaceViolet,
                            text: 'Marca · $brand',
                          ),
                        if (current.model case final model?)
                          _SpecRow(
                            icon: Icons.devices_other_outlined,
                            color: marketplaceEvergreen,
                            text: 'Modelo · $model',
                            last: true,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              AnimatedEntrance(
                index: 3,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Descripción', style: theme.titleMedium),
                        const SizedBox(height: 8),
                        Text(current.description, style: theme.bodyLarge),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              AnimatedEntrance(
                index: 4,
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    if (superUserMode)
                      FilledButton.icon(
                        onPressed: current.id.isEmpty
                            ? null
                            : () => _pushSuperAdminPanel(
                                context,
                                listingId: current.id,
                              ),
                        icon: const Icon(Icons.admin_panel_settings_rounded),
                        label: const Text('Gestionar en SuperAdmin'),
                      )
                    else ...[
                      if (messagePage case final page?
                          when hasSeller &&
                              (isOwn || current.status != ListingStatus.sold))
                        FilledButton.icon(
                          onPressed: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (context) => page(context, current),
                            ),
                          ),
                          icon: const Icon(Icons.chat_bubble_outline),
                          label: Text(isOwn ? 'Ver mensajes' : 'Enviar mensaje'),
                        ),
                      if (purchasePage case final page?
                          when hasSeller && !isOwn && price != null && !isSold)
                        FilledButton.tonalIcon(
                          onPressed: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (context) => page(context, current),
                            ),
                          ),
                          icon: const Icon(Icons.shopping_bag_outlined),
                          label: const Text('Solicitar compra'),
                        ),
                      if (reportPage case final page?
                          when hasSeller && !isOwn && !isSold)
                        OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (context) => page(context, current),
                            ),
                          ),
                          icon: const Icon(Icons.flag_outlined),
                          label: const Text('Reportar anuncio'),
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

class _SpecRow extends StatelessWidget {
  const _SpecRow({
    required this.icon,
    required this.color,
    required this.text,
    this.last = false,
  });

  final IconData icon;
  final Color color;
  final String text;
  final bool last;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: last ? 0 : 8),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
