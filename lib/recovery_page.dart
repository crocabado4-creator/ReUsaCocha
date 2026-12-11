import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'firebase_connection.dart';
import 'marketplace_theme.dart';

String? lastRecoveryEmail;

String recoveryTicketId(String email) {
  final normalized = email.trim().toLowerCase();
  var h1 = 0x811c9dc5;
  var h2 = 0x1a2b3c4d;
  var h3 = 0x5f6e7d8c;
  for (final unit in normalized.codeUnits) {
    h1 = ((h1 ^ unit) * 0x01000193) & 0x7fffffff;
    h2 = ((h2 * 33) ^ (unit + 17)) & 0x7fffffff;
    h3 = ((h3 * 131) + unit + 31) & 0x7fffffff;
  }
  final raw =
      h1.toRadixString(36).padLeft(7, '0') +
      h2.toRadixString(36).padLeft(7, '0') +
      h3.toRadixString(36).padLeft(6, '0');
  return raw.substring(0, 20);
}

class RecoveryPage extends StatefulWidget {
  const RecoveryPage({super.key, this.previewVerificationForm = false});

  @visibleForTesting
  final bool previewVerificationForm;

  @override
  State<RecoveryPage> createState() => _RecoveryPageState();
}

class _RecoveryPageState extends State<RecoveryPage> {
  final _email = TextEditingController();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _ci = TextEditingController();
  final _phone = TextEditingController();
  DateTime? _birthDate;
  DocumentReference<Map<String, dynamic>>? _request;
  bool _busy = false;
  int _remainingAttempts = 3;
  String? _message;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    final remembered = lastRecoveryEmail;
    final db = maybeFirestore;
    if (remembered != null && remembered.isNotEmpty) {
      _email.text = remembered;
      if (db != null) {
        _request = db
            .collection('solicitudesRecuperacion')
            .doc(recoveryTicketId(remembered));
      }
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _firstName.dispose();
    _lastName.dispose();
    _ci.dispose();
    _phone.dispose();
    super.dispose();
  }

  String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 18, now.month, now.day),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Selecciona tu fecha de nacimiento',
    );
    if (mounted && selected != null) {
      setState(() => _birthDate = selected);
    }
  }

  Future<void> _createOrResumeRequest() async {
    final email = _email.text.trim().toLowerCase();
    if (!email.contains('@') || _busy) {
      setState(() {
        _message = 'Escribe el correo de tu cuenta.';
        _error = true;
      });
      return;
    }
    final db = maybeFirestore;
    if (db == null) return;
    setState(() {
      _busy = true;
      _message = null;
      _remainingAttempts = 3;
    });
    try {
      if (maybeAuth?.currentUser?.isAnonymous == true) {
        await auth.signOut();
      }
      final ref = db
          .collection('solicitudesRecuperacion')
          .doc(recoveryTicketId(email));
      final existing = await ref.get(const GetOptions(source: Source.server));
      final existingStatus = existing.data()?['estado'];
      if (!existing.exists ||
          existingStatus == 'rejected' ||
          existingStatus == 'verified' ||
          existingStatus == 'failed') {
        await ref.set({
          'email': email,
          'estado': 'pending',
          'creadoEn': FieldValue.serverTimestamp(),
        });
      }
      lastRecoveryEmail = email;
      if (!mounted) return;
      setState(() {
        _request = ref;
        _message = existingStatus == 'approved'
            ? 'Tu solicitud fue aceptada por el SuperUsuario. Completa el formulario de verificación.'
            : 'Solicitud enviada. Espera la notificación de aceptación del SuperUsuario.';
        _error = false;
      });
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() {
          _message = error.code == 'permission-denied'
              ? 'No se pudo enviar la solicitud. Publica las reglas de Firestore actualizadas.'
              : 'No se pudo enviar la solicitud. Revisa tu conexión.';
          _error = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _normalizePart(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _verifyIdentity(
    DocumentReference<Map<String, dynamic>>? ref,
    String email,
  ) async {
    if (_busy) return;
    final firstName = _normalizePart(_firstName.text);
    final lastName = _normalizePart(_lastName.text);
    final ci = _ci.text.trim().toUpperCase();
    final phone = _phone.text.trim();
    if (firstName.isEmpty ||
        lastName.isEmpty ||
        ci.isEmpty ||
        phone.isEmpty ||
        _birthDate == null) {
      setState(() {
        _message =
            'Completa todos los campos: nombre, apellido, CI, número de celular y fecha de nacimiento.';
        _error = true;
      });
      return;
    }
    if (ref == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ref.update({
        'estado': 'verified',
        'nombreVerificado': '$firstName $lastName',
        'ciVerificado': ci,
        'telefonoVerificado': phone,
        'fechaNacimientoVerificada': _formatDate(_birthDate!),
        'verificadoEn': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      await Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          builder: (_) => NewPasswordRecoveryPage(email: email),
        ),
      );
    } on FirebaseException catch (error) {
      if (!mounted) return;
      if (error.code == 'permission-denied') {
        final nextAttempts = _remainingAttempts - 1;
        if (nextAttempts <= 0) {
          try {
            await ref.update({
              'estado': 'failed',
              'fallidoEn': FieldValue.serverTimestamp(),
            });
          } on FirebaseException {
            // La UI igualmente bloquea el acceso si falló el formulario.
          }
          if (!mounted) return;
          setState(() {
            _remainingAttempts = 0;
            _message =
                'Verificación fallida. Tus datos no coinciden con el propietario de la cuenta; no puedes cambiar la contraseña ni ingresar.';
            _error = true;
          });
        } else {
          setState(() {
            _remainingAttempts = nextAttempts;
            _message =
                'Los datos ingresados no coinciden con la cuenta. Te quedan $nextAttempts intentos antes de bloquear esta solicitud.';
            _error = true;
          });
        }
      } else {
        setState(() {
          _message = error.message ?? 'No se pudo verificar la identidad.';
          _error = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _identityVerificationForm(
    BuildContext context,
    DocumentReference<Map<String, dynamic>>? requestRef,
    String email,
  ) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: marketplaceTeal),
              ),
              child: const Row(
                children: [
                  Icon(Icons.verified_user_outlined, color: marketplaceTeal),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'El SuperUsuario aceptó tu solicitud. Verifica tus datos para pasar al cambio de contraseña.',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Formulario de verificación de cuenta',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Ingresa exactamente los datos registrados en tu cuenta (intentos restantes: $_remainingAttempts).',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _firstName,
              enabled: !_busy && _remainingAttempts > 0,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Nombre',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _lastName,
              enabled: !_busy && _remainingAttempts > 0,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Apellido',
                prefixIcon: Icon(Icons.person_pin_outlined),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ci,
              enabled: !_busy && _remainingAttempts > 0,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Carnet de identidad (CI)',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phone,
              enabled: !_busy && _remainingAttempts > 0,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Número de celular',
                prefixIcon: Icon(Icons.phone_android_outlined),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _busy || _remainingAttempts <= 0
                  ? null
                  : _pickBirthDate,
              icon: const Icon(Icons.cake_outlined),
              label: Text(
                _birthDate == null
                    ? 'Seleccionar fecha de nacimiento'
                    : 'Fecha de nacimiento: ${_birthDate!.day.toString().padLeft(2, '0')}/${_birthDate!.month.toString().padLeft(2, '0')}/${_birthDate!.year}',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy || _remainingAttempts <= 0
                  ? null
                  : () => _verifyIdentity(requestRef, email),
              icon: const Icon(Icons.verified_outlined),
              label: const Text('Verificar'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recuperar contraseña')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: marketplaceTeal.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.lock_reset_outlined,
                              color: marketplaceTeal,
                              size: 28,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Recuperación de cuenta',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const Text(
                                  'Envía tu solicitud al SuperUsuario. Cuando la acepte, se abrirá el formulario de verificación.',
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Correo electrónico de tu cuenta',
                          prefixIcon: Icon(Icons.mail_outline),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _busy ? null : _createOrResumeRequest,
                        icon: const Icon(Icons.send_outlined),
                        label: const Text('Enviar solicitud de recuperación'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (widget.previewVerificationForm)
                _identityVerificationForm(
                  context,
                  null,
                  _email.text.trim().toLowerCase(),
                )
              else if (_request case final request?)
                StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  stream: request.snapshots(),
                  builder: (context, snapshot) {
                    final data = snapshot.data?.data();
                    if (data == null) return const SizedBox.shrink();
                    final status = data['estado'] is String
                        ? data['estado'] as String
                        : 'pending';
                    final email = data['email'] is String
                        ? data['email'] as String
                        : _email.text.trim().toLowerCase();

                    if (status == 'pending') {
                      return const MarketplaceNotice(
                        title: 'Esperando aceptación del SuperUsuario',
                        description:
                            'Tu notificación llegó al panel de SuperUsuario. Apenas acepte, aparecerá aquí el formulario de verificación.',
                        icon: Icons.hourglass_top_rounded,
                        loading: true,
                      );
                    }
                    if (status == 'rejected') {
                      return const MarketplaceNotice(
                        title: 'Solicitud rechazada',
                        description:
                            'El SuperUsuario rechazó esta solicitud. No es posible continuar con la recuperación.',
                        icon: Icons.cancel_outlined,
                      );
                    }
                    if (status == 'failed') {
                      return const MarketplaceNotice(
                        title: 'Verificación fallida · Acceso denegado',
                        description:
                            'Fallaste el formulario de recuperación de datos personales. No puedes cambiar la contraseña ni ingresar a la cuenta.',
                        icon: Icons.gpp_bad_outlined,
                      );
                    }
                    if (status == 'verified') {
                      return MarketplaceNotice(
                        title: 'Identidad verificada',
                        description:
                            'Tus datos personales fueron validados. Continúa a la ventana de nueva contraseña.',
                        icon: Icons.verified_rounded,
                        actions: [
                          FilledButton.icon(
                            onPressed: () =>
                                Navigator.of(context).pushReplacement<void, void>(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        NewPasswordRecoveryPage(email: email),
                                  ),
                                ),
                            icon: const Icon(Icons.password_rounded),
                            label: const Text('Ir a nueva contraseña'),
                          ),
                        ],
                      );
                    }
                    if (status == 'approved') {
                      return _identityVerificationForm(
                        context,
                        request,
                        email,
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              if (_message case final message?) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _error
                        ? marketplaceCrimson.withValues(alpha: .1)
                        : marketplaceTeal.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    message,
                    style: TextStyle(
                      color: _error ? marketplaceCrimson : marketplaceTeal,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
              if (_busy) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class NewPasswordRecoveryPage extends StatefulWidget {
  const NewPasswordRecoveryPage({super.key, required this.email});

  final String email;

  @override
  State<NewPasswordRecoveryPage> createState() =>
      _NewPasswordRecoveryPageState();
}

class _NewPasswordRecoveryPageState extends State<NewPasswordRecoveryPage> {
  final _form = GlobalKey<FormState>();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _showPassword = false;
  bool _busy = false;
  bool _saved = false;
  String? _message;
  bool _error = false;

  @override
  void dispose() {
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<String?> _fetchEmulatorOobCode(String email) async {
    if (firebaseEmulatorHost.isEmpty) return null;
    final uri = Uri.parse(
      'http://$firebaseEmulatorHost:9099/emulator/v1/projects/demo-reusa-cocha/oobCodes',
    );
    final response = await http.get(uri);
    if (response.statusCode != 200) return null;
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return null;
    final codes = decoded['oobCodes'];
    if (codes is! List) return null;
    for (final entry in codes.reversed) {
      if (entry is Map &&
          entry['email']?.toString().toLowerCase() == email &&
          entry['requestType'] == 'PASSWORD_RESET' &&
          entry['oobCode'] is String) {
        return entry['oobCode'] as String;
      }
    }
    return null;
  }

  Future<void> _saveNewPassword() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final email = widget.email.trim().toLowerCase();
      final password = _newPassword.text;
      if (firebaseEmulatorHost.isNotEmpty) {
        await auth.setLanguageCode('es');
        await auth.sendPasswordResetEmail(email: email);
        final oobCode = await _fetchEmulatorOobCode(email);
        if (oobCode == null) {
          throw FirebaseAuthException(code: 'invalid-action-code');
        }
        await auth.confirmPasswordReset(code: oobCode, newPassword: password);
        if (!mounted) return;
        setState(() {
          _saved = true;
          _message =
              '¡Nueva contraseña guardada! Ya puedes iniciar sesión normalmente.';
          _error = false;
        });
      } else {
        await auth.setLanguageCode('es');
        await auth.sendPasswordResetEmail(email: email);
        if (!mounted) return;
        setState(() {
          _saved = true;
          _message =
              'Se envió el enlace oficial de restablecimiento a $email. Ábrelo desde tu correo para confirmar el cambio de contraseña y luego inicia sesión normalmente.';
          _error = false;
        });
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        setState(() {
          _message = error.code == 'invalid-action-code'
              ? 'El enlace de restablecimiento no es válido o expiró.'
              : error.message ?? 'No se pudo actualizar la contraseña.';
          _error = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Nueva contraseña')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.verified_rounded,
                              color: marketplaceTeal,
                              size: 28,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Identidad verificada',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    'Cuenta: ${widget.email}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Establece tu nueva contraseña',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _newPassword,
                        enabled: !_busy && !_saved,
                        obscureText: !_showPassword,
                        decoration: InputDecoration(
                          labelText: 'Nueva contraseña',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _showPassword = !_showPassword),
                            icon: Icon(
                              _showPassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                          ),
                        ),
                        validator: (value) => value != null && value.length >= 6
                            ? null
                            : 'Introduce al menos 6 caracteres.',
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _confirmPassword,
                        enabled: !_busy && !_saved,
                        obscureText: !_showPassword,
                        decoration: const InputDecoration(
                          labelText: 'Confirmar nueva contraseña',
                          prefixIcon: Icon(Icons.check_circle_outline),
                        ),
                        validator: (value) => value == _newPassword.text
                            ? null
                            : 'Las contraseñas no coinciden.',
                      ),
                      const SizedBox(height: 16),
                      if (!_saved)
                        FilledButton.icon(
                          onPressed: _busy ? null : _saveNewPassword,
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('Guardar contraseña'),
                        )
                      else
                        FilledButton.icon(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.login_rounded),
                          label: const Text('Entrar a mi cuenta'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (_message case final message?) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _error
                      ? marketplaceCrimson.withValues(alpha: .1)
                      : marketplaceTeal.withValues(alpha: .1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  message,
                  style: TextStyle(
                    color: _error ? marketplaceCrimson : marketplaceTeal,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            if (_busy) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
    ),
  );
}
