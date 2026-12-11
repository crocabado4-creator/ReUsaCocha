import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'firebase_connection.dart';
import 'marketplace_terms.dart';
import 'marketplace_theme.dart';
import 'sign_in_page.dart';

bool _hasSuperUserRole(Object? value) =>
    value is String && value.trim().toLowerCase() == 'superusuario';

class MarketplaceAccess extends StatefulWidget {
  const MarketplaceAccess({super.key, required this.builder});

  final Widget Function(BuildContext context, User user, bool isSuperUser)
  builder;

  @override
  State<MarketplaceAccess> createState() => _MarketplaceAccessState();
}

class _MarketplaceAccessState extends State<MarketplaceAccess> {
  late var _session = _watchSession();

  Stream<({User user, bool isSuperUser})?> _watchSession({
    bool refresh = false,
  }) {
    var refreshToken = refresh;
    return auth.idTokenChanges().asyncMap((user) async {
      if (user == null || user.isAnonymous) return null;
      final forceRefresh = refreshToken;
      refreshToken = false;
      final claims = (await user.getIdTokenResult(forceRefresh)).claims;
      final isSuperUser =
          _hasSuperUserRole(claims?['role']) ||
          (claims?.containsKey('role') == false &&
              claims?['moderator'] == true);
      return (user: user, isSuperUser: isSuperUser);
    });
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: authTransitionInProgress,
    builder: (context, authenticating, _) => StreamBuilder(
      stream: _session,
      builder: (context, snapshot) {
        if (authenticating) return const SignInPage();
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _AccountStatus(
            title: 'Verificando la sesión',
            loading: true,
          );
        }
        if (snapshot.hasError) {
          return _AccountStatus(
            title: 'No se pudo verificar la sesión',
            description:
                'Comprueba la conexión o vuelve a iniciar sesión para actualizar el acceso.',
            icon: Icons.sync_problem,
            signedIn: auth.currentUser != null,
            onRetry: () =>
                setState(() => _session = _watchSession(refresh: true)),
          );
        }
        final session = snapshot.data;
        if (session == null) return const SignInPage();
        return _TermsAccess(
          key: ValueKey(session.user.uid),
          user: session.user,
          claimsSuperUser: session.isSuperUser,
          builder: (context, isSuperUser) =>
              widget.builder(context, session.user, isSuperUser),
        );
      },
    ),
  );
}

class _TermsAccess extends StatefulWidget {
  const _TermsAccess({
    super.key,
    required this.user,
    required this.claimsSuperUser,
    required this.builder,
  });

  final User user;
  final bool claimsSuperUser;
  final Widget Function(BuildContext, bool) builder;

  @override
  State<_TermsAccess> createState() => _TermsAccessState();
}

typedef _FirestoreDocument = DocumentSnapshot<Map<String, dynamic>>;

const privateRegistrationKeys = {'ci', 'fechaNacimiento', 'direccion'};

Map<String, dynamic> registrationProfileFields(Map<String, String> data) => {
  for (final entry in data.entries)
    if (!privateRegistrationKeys.contains(entry.key)) entry.key: entry.value,
};

Map<String, dynamic> registrationPrivateFields(Map<String, String> data) => {
  for (final key in privateRegistrationKeys) key: ?data[key],
};

class _TermsAccessState extends State<_TermsAccess> {
  late final _profile = firestore.collection('usuarios').doc(widget.user.uid);
  late final _role = firestore.collection('roles').doc(widget.user.uid);
  late Stream<_FirestoreDocument> _profiles;
  late Stream<_FirestoreDocument> _roles;
  _FirestoreDocument? _verifiedProfile;
  _FirestoreDocument? _verifiedRole;
  Timer? _connectionTimer;
  bool _connectionDelayed = false;
  bool _provisioningProfile = false;

  bool get _isReturningAccount {
    final created = widget.user.metadata.creationTime;
    final lastSignIn = widget.user.metadata.lastSignInTime;
    return created != null &&
        lastSignIn != null &&
        created.isBefore(lastSignIn.subtract(const Duration(seconds: 2)));
  }

  @override
  void initState() {
    super.initState();
    _watchProfile();
  }

  void _watchProfile() {
    _connectionTimer?.cancel();
    _connectionDelayed = false;
    _verifiedProfile = null;
    _verifiedRole = null;
    _profiles = _verifiedSnapshots(
      _profile,
      (snapshot) => _verifiedProfile = snapshot,
      provisionLegacyProfile: true,
    );
    _roles = _verifiedSnapshots(_role, (snapshot) => _verifiedRole = snapshot);
    _connectionTimer = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => _connectionDelayed = true);
    });
  }

  Stream<_FirestoreDocument> _verifiedSnapshots(
    DocumentReference<Map<String, dynamic>> reference,
    ValueChanged<_FirestoreDocument> remember, {
    bool provisionLegacyProfile = false,
  }) => reference.snapshots(includeMetadataChanges: true).asyncMap((
    snapshot,
  ) async {
    if (!snapshot.metadata.isFromCache && !snapshot.metadata.hasPendingWrites) {
      remember(snapshot);
      if (provisionLegacyProfile &&
          !snapshot.exists &&
          (pendingRegistrationTermsVersion != null ||
              pendingRegistrationPersonalData != null ||
              _isReturningAccount) &&
          !_provisioningProfile &&
          widget.user.email != null) {
        _provisioningProfile = true;
        if (mounted) setState(() {});
        try {
          final acceptedVersion = pendingRegistrationTermsVersion;
          final personalData = pendingRegistrationPersonalData;
          final privateProfile = firestore
              .collection('datosPrivados')
              .doc(widget.user.uid);
          await firestore.runTransaction((transaction) async {
            final current = await transaction.get(reference);
            if (current.exists) return;
            final profile = <String, dynamic>{'email': widget.user.email};
            if (personalData != null) {
              profile.addAll(registrationProfileFields(personalData));
              transaction.set(
                privateProfile,
                registrationPrivateFields(personalData),
                SetOptions(merge: true),
              );
            }
            if (acceptedVersion != null) {
              profile['versionTerminos'] = acceptedVersion;
              profile['aceptoTerminosEn'] = FieldValue.serverTimestamp();
            } else if (personalData == null) {
              profile['legacyProfile'] = true;
            }
            transaction.set(reference, profile);
          });
          if (acceptedVersion != null || personalData != null) {
            pendingRegistrationTermsVersion = null;
            pendingRegistrationPersonalData = null;
          }
        } finally {
          _provisioningProfile = false;
          if (mounted) setState(() {});
        }
      } else if (provisionLegacyProfile &&
          snapshot.exists &&
          (pendingRegistrationTermsVersion != null ||
              pendingRegistrationPersonalData != null)) {
        final acceptedVersion = pendingRegistrationTermsVersion;
        final personalData = pendingRegistrationPersonalData;
        final privateProfile = firestore
            .collection('datosPrivados')
            .doc(widget.user.uid);
        await firestore.runTransaction((transaction) async {
          final current = await transaction.get(reference);
          final data = current.data();
          final storedVersion = data?['versionTerminos'];
          final updates = <String, dynamic>{};
          if (acceptedVersion != null &&
              !(storedVersion is int &&
                  storedVersion >= acceptedVersion &&
                  data?['aceptoTerminosEn'] is Timestamp)) {
            updates['versionTerminos'] = acceptedVersion;
            updates['aceptoTerminosEn'] = FieldValue.serverTimestamp();
          }
          if (personalData != null) {
            updates.addAll(registrationProfileFields(personalData));
            transaction.set(
              privateProfile,
              registrationPrivateFields(personalData),
              SetOptions(merge: true),
            );
          }
          if (updates.isNotEmpty) transaction.update(reference, updates);
        });
        pendingRegistrationTermsVersion = null;
        pendingRegistrationPersonalData = null;
      } else if (provisionLegacyProfile &&
          snapshot.exists &&
          snapshot.data()?['suspendido'] != true) {
        final data = snapshot.data();
        final storedVersion = data?['versionTerminos'];
        final hasAcceptance =
            storedVersion is int &&
            storedVersion >= 1 &&
            data?['aceptoTerminosEn'] is Timestamp;
        if (!hasAcceptance && data?['legacyProfile'] != true) {
          await firestore.runTransaction((transaction) async {
            final current = await transaction.get(reference);
            if (current.exists && current.data()?['legacyProfile'] != true) {
              transaction.update(reference, {'legacyProfile': true});
            }
          });
        }
      }
      if (_verifiedRole != null && _verifiedProfile != null) {
        _connectionTimer?.cancel();
      }
    }
    return snapshot;
  });

  @override
  void dispose() {
    _connectionTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _roles,
    builder: (context, role) => StreamBuilder(
      stream: _profiles,
      builder: (context, profile) => _accountState(
        context,
        (profile.connectionState == ConnectionState.waiting
                ? null
                : profile.error) ??
            (role.connectionState == ConnectionState.waiting
                ? null
                : role.error),
      ),
    ),
  );

  Widget _accountState(BuildContext context, Object? error) {
    final role = _verifiedRole;
    final profile = _verifiedProfile;
    final roleData = role?.data();
    final isSuperUser = role?.exists == true
        ? _hasSuperUserRole(roleData?['role'])
        : widget.claimsSuperUser;
    final label = role == null
        ? null
        : (isSuperUser ? 'SuperUsuario' : 'Usuario');
    if (error != null) {
      final denied =
          error is FirebaseException && error.code == 'permission-denied';
      return _AccountStatus(
        title: denied
            ? 'Firebase bloqueó el acceso al perfil'
            : 'No se pudo cargar el perfil',
        description: denied
            ? 'Publica las reglas actualizadas desde la carpeta del proyecto con:\nfirebase.cmd deploy --only firestore:rules --project reusa-cocha\nLuego pulsa Reintentar.'
            : 'Comprueba la conexión con Firebase y vuelve a intentar.',
        role: label,
        signedIn: true,
        icon: denied ? Icons.lock_outline : Icons.cloud_off_outlined,
        onRetry: () => setState(_watchProfile),
      );
    }
    if (profile == null || label == null) {
      return _AccountStatus(
        title: _connectionDelayed
            ? 'Esperando a Firebase'
            : 'Cargando tu cuenta',
        description: _connectionDelayed
            ? 'Comprueba tu conexión. Si estás usando los emuladores, verifica que Authentication y Firestore estén en ejecución.'
            : 'Estamos verificando tu rol y perfil.',
        role: label,
        signedIn: true,
        loading: !_connectionDelayed,
        icon: Icons.cloud_off_outlined,
        onRetry: _connectionDelayed ? () => setState(_watchProfile) : null,
      );
    }
    if (!profile.exists) {
      if (_provisioningProfile) {
        return const _AccountStatus(
          title: 'Preparando tu cuenta',
          description: 'Estamos configurando tu perfil.',
          loading: true,
          signedIn: true,
        );
      }
      return _AccountStatus(
        title: 'No se encontró tu perfil',
        description:
            'No se pudo completar el perfil de esta cuenta. Reintenta o contacta al administrador. El inicio de sesión no volverá a mostrar los términos.',
        role: label,
        signedIn: true,
        icon: Icons.person_search_outlined,
        onRetry: () => setState(_watchProfile),
      );
    }
    final data = profile.data();
    if (data?['suspendido'] == true) {
      final reason = data?['motivoSuspension'];
      return _AccountStatus(
        title: 'Tu cuenta está suspendida',
        description: reason is String
            ? reason
            : 'El SuperUsuario puede revisar el estado de tu cuenta.',
        role: label,
        signedIn: true,
        icon: Icons.lock_person_outlined,
      );
    }
    return widget.builder(context, isSuperUser);
  }
}

class _AccountStatus extends StatelessWidget {
  const _AccountStatus({
    required this.title,
    this.description,
    this.role,
    this.icon = Icons.info_outline,
    this.loading = false,
    this.signedIn = false,
    this.onRetry,
  });

  final String title;
  final String? description;
  final String? role;
  final IconData icon;
  final bool loading;
  final bool signedIn;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(role ?? 'Mi cuenta'),
      actions: [
        if (signedIn)
          IconButton(
            onPressed: auth.signOut,
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
          ),
      ],
    ),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: MarketplaceNotice(
          title: title,
          description: description,
          icon: icon,
          loading: loading,
          actions: [
            if (onRetry != null)
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
          ],
        ),
      ),
    ),
  );
}
