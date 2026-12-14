import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'firebase_connection.dart';
import 'listing.dart';
import 'marketplace_access.dart';
import 'marketplace_terms.dart';
import 'marketplace_theme.dart';
import 'recovery_page.dart';

/// Keeps [SignInPage] mounted across auth transitions until navigation finishes.
final ValueNotifier<bool> authTransitionInProgress = ValueNotifier<bool>(false);

class SignInPage extends StatefulWidget {
  const SignInPage({super.key});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _names = TextEditingController();
  final _surnames = TextEditingController();
  final _phone = TextEditingController();
  final _ci = TextEditingController();
  final _address = TextEditingController();
  final _area = TextEditingController();
  DateTime? _birthDate;
  String _department = 'Cochabamba';
  bool _busy = false;
  bool _register = false;
  bool _showPassword = false;
  int? _acceptedTermsVersion;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _names.dispose();
    _surnames.dispose();
    _phone.dispose();
    _ci.dispose();
    _address.dispose();
    _area.dispose();
    super.dispose();
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Selecciona tu fecha de nacimiento',
    );
    if (mounted && selected != null) setState(() => _birthDate = selected);
  }

  String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    if (_register && _birthDate == null) {
      setState(() => _error = 'Selecciona tu fecha de nacimiento.');
      return;
    }
    if (_register && _acceptedTermsVersion == null) {
      setState(
        () => _error = 'Lee y acepta los términos para crear tu cuenta.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    authTransitionInProgress.value = true;
    try {
      final email = _email.text.trim().toLowerCase();
      final password = _password.text;
      final currentUser = auth.currentUser;
      if (_register) {
        final terms = await loadMarketplaceTerms();
        if (_acceptedTermsVersion != terms.version) {
          if (mounted) {
            setState(() {
              _acceptedTermsVersion = null;
              _error =
                  'Los términos cambiaron. Revísalos y acepta la versión actual.';
            });
          }
          return;
        }

        final personalData = {
          'nombres': _names.text.trim(),
          'apellidos': _surnames.text.trim(),
          'telefono': _phone.text.trim(),
          'zona': _area.text.trim(),
          'ci': _ci.text.trim().toUpperCase(),
          'fechaNacimiento': _formatDate(_birthDate!),
          'direccion': _address.text.trim(),
          'departamento': _department,
        };
        pendingRegistrationTermsVersion = terms.version;
        pendingRegistrationPersonalData = personalData;

        final linkingAnonymous = currentUser != null && currentUser.isAnonymous;
        final credential = linkingAnonymous
            ? await currentUser.linkWithCredential(
                EmailAuthProvider.credential(email: email, password: password),
              )
            : await auth.createUserWithEmailAndPassword(
                email: email,
                password: password,
              );
        final registeredUser = credential.user;
        if (registeredUser == null) {
          throw FirebaseAuthException(code: 'user-not-found');
        }
        if (linkingAnonymous) await registeredUser.getIdToken(true);

        final profileRef = firestore
            .collection('usuarios')
            .doc(registeredUser.uid);
        final privateRef = firestore
            .collection('datosPrivados')
            .doc(registeredUser.uid);
        await firestore.runTransaction((transaction) async {
          final existing = await transaction.get(profileRef);
          if (!existing.exists) {
            transaction.set(profileRef, {
              'email': registeredUser.email ?? email,
              ...registrationProfileFields(personalData),
              'versionTerminos': terms.version,
              'aceptoTerminosEn': FieldValue.serverTimestamp(),
            });
            transaction.set(
              privateRef,
              registrationPrivateFields(personalData),
            );
          }
        });
        pendingRegistrationTermsVersion = null;
        pendingRegistrationPersonalData = null;

        if (navigator.mounted) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                '¡Cuenta creada con éxito! Bienvenido a ReUsa Cocha.',
              ),
            ),
          );
          navigator.popUntil((route) => route.isFirst);
        }
      } else {
        final credential = await auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        final signedUser = credential.user;
        if (signedUser != null) {
          final profileRef = firestore
              .collection('usuarios')
              .doc(signedUser.uid);
          final profileSnap = await profileRef.get(
            const GetOptions(source: Source.server),
          );
          if (!profileSnap.exists && signedUser.email != null) {
            await profileRef.set({
              'email': signedUser.email,
              'legacyProfile': true,
            });
          } else if (profileSnap.data()?['suspendido'] == true) {
            final reason = profileSnap.data()?['motivoSuspension'];
            await auth.signOut();
            if (!mounted) return;
            setState(() {
              _error = reason is String && reason.isNotEmpty
                  ? 'Cuenta suspendida: $reason'
                  : 'Tu cuenta está suspendida.';
            });
            return;
          }
        }
        if (navigator.mounted) {
          messenger.showSnackBar(
            const SnackBar(content: Text('¡Sesión iniciada! Bienvenido.')),
          );
          navigator.popUntil((route) => route.isFirst);
        }
      }
    } on FirebaseAuthException catch (error) {
      pendingRegistrationTermsVersion = null;
      pendingRegistrationPersonalData = null;
      if (mounted) {
        setState(
          () => _error = switch (error.code) {
            'network-request-failed' =>
              'Revisa tu conexión e intenta de nuevo.',
            'email-already-in-use' || 'credential-already-in-use' =>
              'Ya existe una cuenta con ese correo.',
            'weak-password' => 'La contraseña no cumple los requisitos.',
            'invalid-email' => 'Introduce un correo válido.',
            'too-many-requests' =>
              'Demasiados intentos. Vuelve a intentarlo más tarde.',
            'operation-not-allowed' =>
              'Habilita el acceso por correo y contraseña en Firebase Authentication.',
            'user-disabled' => 'El acceso a esta cuenta está deshabilitado.',
            _ => 'No se pudo acceder. Revisa el correo y la contraseña.',
          },
        );
      }
    } on FirebaseException catch (error) {
      pendingRegistrationTermsVersion = null;
      pendingRegistrationPersonalData = null;
      if (mounted) {
        setState(
          () => _error = error.code == 'permission-denied'
              ? 'Firebase rechazó la creación del perfil. Publica las reglas actualizadas e inténtalo de nuevo.'
              : 'No se pudieron cargar o guardar los datos. Revisa la conexión.',
        );
      }
    } finally {
      authTransitionInProgress.value = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reviewTerms() async {
    if (_busy) return;
    try {
      final version = await showRegistrationTerms(context);
      if (mounted && version != null) {
        setState(() {
          _acceptedTermsVersion = version;
          _error = null;
        });
      }
    } on FirebaseException {
      if (mounted) {
        setState(
          () => _error =
              'No se pudieron cargar los términos. Revisa tu conexión e inténtalo de nuevo.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ReUsa Cocha')),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 720;
              final form = _accessForm(context);
              final welcome = _welcome(context, wide);
              return wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 5,
                          child: AnimatedEntrance(child: welcome),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          flex: 6,
                          child: AnimatedEntrance(index: 2, child: form),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        AnimatedEntrance(child: welcome),
                        const SizedBox(height: 14),
                        AnimatedEntrance(index: 2, child: form),
                      ],
                    );
            },
          ),
        ),
      ),
    ),
  );

  Widget _welcome(BuildContext context, bool wide) => Container(
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
    constraints: BoxConstraints(minHeight: wide ? 380 : 0),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(26),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [marketplaceEvergreen, marketplaceTeal, marketplaceIndigo],
      ),
      boxShadow: [
        BoxShadow(
          color: marketplaceEvergreen.withValues(alpha: .18),
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    child: Stack(
      children: [
        Positioned(
          right: -28,
          top: -32,
          child: Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: .08),
            ),
          ),
        ),
        Positioned(
          left: -30,
          bottom: -36,
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: marketplaceMint.withValues(alpha: .14),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.all(wide ? 32 : 22),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFD1FAE5),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.eco_rounded,
                  color: marketplaceEvergreen,
                  size: 32,
                ),
              ),
              SizedBox(height: wide ? 24 : 14),
              AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                child: Column(
                  key: ValueKey(_register),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _register ? 'Únete a ReUsa Cocha' : 'Bienvenido de nuevo',
                      style: Theme.of(
                        context,
                      ).textTheme.headlineSmall?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _register
                          ? 'Completa tus datos personales y acepta los términos. Al crear tu cuenta irás directo al Inicio con productos de tu departamento.'
                          : 'Compra, publica equipos verificados, chatea con vendedores y explora el mapa de cercanía.',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final item in const [
                    (Icons.verified_user_outlined, 'Publicaciones revisadas'),
                    (Icons.map_outlined, 'Mapa cercano'),
                    (Icons.chat_bubble_outline, 'Chat directo'),
                  ])
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .26),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(item.$1, color: Colors.white, size: 15),
                          const SizedBox(width: 6),
                          Text(
                            item.$2,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _accessForm(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: theme.colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: marketplaceEvergreen.withValues(alpha: .06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: AnimatedSize(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: AutofillGroup(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.login_rounded),
                    label: Text('Iniciar sesión'),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.person_add_alt_1_outlined),
                    label: Text('Registrarse'),
                  ),
                ],
                selected: {_register},
                onSelectionChanged: _busy
                    ? null
                    : (selection) => setState(() {
                        _register = selection.first;
                        _acceptedTermsVersion = null;
                        _error = null;
                      }),
              ),
              const SizedBox(height: 18),
              if (_register) ...[
                Text(
                  'Datos personales',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: marketplaceTeal,
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _names,
                  enabled: !_busy,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nombres',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (value) =>
                      value!.trim().isNotEmpty ? null : 'Escribe tus nombres.',
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _surnames,
                  enabled: !_busy,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Apellidos',
                    prefixIcon: Icon(Icons.person_pin_outlined),
                  ),
                  validator: (value) => value!.trim().isNotEmpty
                      ? null
                      : 'Escribe tus apellidos.',
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _ci,
                  enabled: !_busy,
                  maxLength: 20,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Carnet de identidad (CI)',
                    helperText:
                        'Privado: solo se usa para verificar tu cuenta.',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  validator: (value) =>
                      RegExp(r'^[A-Za-z0-9-]{5,20}$').hasMatch(value!.trim())
                      ? null
                      : 'Escribe un CI válido (5 a 20 caracteres).',
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _phone,
                  enabled: !_busy,
                  maxLength: 20,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Número de celular',
                    prefixIcon: Icon(Icons.phone_android_outlined),
                  ),
                  validator: (value) {
                    final digits = value!.replaceAll(RegExp(r'[^0-9]'), '');
                    return digits.length >= 7 &&
                            digits.length <= 15 &&
                            RegExp(r'^\+?[0-9][0-9 -]*$').hasMatch(value.trim())
                        ? null
                        : 'Escribe un número de celular válido.';
                  },
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pickBirthDate,
                  icon: const Icon(Icons.cake_outlined),
                  label: Text(
                    _birthDate == null
                        ? 'Seleccionar fecha de nacimiento'
                        : 'Fecha de nacimiento: ${_birthDate!.day.toString().padLeft(2, '0')}/${_birthDate!.month.toString().padLeft(2, '0')}/${_birthDate!.year}',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Ubicación',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: marketplaceTeal,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _department,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Departamento',
                    prefixIcon: Icon(Icons.map_outlined),
                  ),
                  items: [
                    for (final department in bolivianDepartments)
                      DropdownMenuItem(
                        value: department,
                        child: Text(department),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(
                          () => _department = value ?? 'Cochabamba',
                        ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _area,
                  enabled: !_busy,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Zona o municipio',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                  validator: (value) => value!.trim().isNotEmpty
                      ? null
                      : 'Escribe tu zona o municipio.',
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _address,
                  enabled: !_busy,
                  maxLength: 200,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Dirección',
                    helperText: 'Privada: nunca se muestra en tus anuncios.',
                    prefixIcon: Icon(Icons.home_outlined),
                  ),
                  validator: (value) => value!.trim().isNotEmpty
                      ? null
                      : 'Escribe tu dirección.',
                ),
                const SizedBox(height: 12),
                Text(
                  'Credenciales de acceso',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: marketplaceTeal,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextFormField(
                controller: _email,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico',
                  prefixIcon: Icon(Icons.mail_outline),
                ),
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                validator: (value) => value!.trim().contains('@')
                    ? null
                    : 'Introduce un correo válido.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                enabled: !_busy,
                decoration: InputDecoration(
                  labelText: 'Contraseña',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _showPassword
                        ? 'Ocultar contraseña'
                        : 'Mostrar contraseña',
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),
                obscureText: !_showPassword,
                textInputAction: TextInputAction.done,
                autofillHints: [
                  _register
                      ? AutofillHints.newPassword
                      : AutofillHints.password,
                ],
                validator: (value) => value!.length >= 6
                    ? null
                    : 'Introduce al menos seis caracteres.',
                onFieldSubmitted: (_) => _submit(),
              ),
              if (_register) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer.withValues(
                      alpha: .45,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _acceptedTermsVersion != null
                          ? marketplaceTeal
                          : theme.colorScheme.outlineVariant,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _acceptedTermsVersion == null
                                ? Icons.policy_outlined
                                : Icons.verified_rounded,
                            color: marketplaceTeal,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _acceptedTermsVersion == null
                                  ? 'Debes aceptar los términos y condiciones.'
                                  : 'Términos aceptados · versión $_acceptedTermsVersion',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _busy ? null : _reviewTerms,
                          icon: const Icon(Icons.open_in_new, size: 18),
                          label: Text(
                            _acceptedTermsVersion == null
                                ? 'Leer y aceptar términos y condiciones'
                                : 'Revisar términos otra vez',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_error case final message?) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.error.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      message,
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              if (_busy) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 10),
              ],
              FilledButton.icon(
                onPressed: _busy || (_register && _acceptedTermsVersion == null)
                    ? null
                    : _submit,
                icon: Icon(
                  _register ? Icons.check_circle_outline : Icons.login_rounded,
                ),
                label: Text(
                  _register ? 'Crear cuenta e ir a Inicio' : 'Iniciar sesión',
                ),
              ),
              if (!_register) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => const RecoveryPage(),
                          ),
                        ),
                  icon: const Icon(Icons.lock_reset_outlined),
                  label: const Text('Recuperar contraseña'),
                ),
              ],
            ],
          ),
        ),
      ),
      ),
    );
  }
}
