import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'firebase_connection.dart';
import 'listing.dart';
import 'marketplace_map.dart';
import 'marketplace_theme.dart';

class ProfileSettingsPage extends StatefulWidget {
  const ProfileSettingsPage({
    super.key,
    required this.uid,
    required this.email,
  });

  final String uid;
  final String email;

  @override
  State<ProfileSettingsPage> createState() => _ProfileSettingsPageState();
}

class _ProfileSettingsPageState extends State<ProfileSettingsPage> {
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  late final _profile = firestore.collection('usuarios').doc(widget.uid);
  bool _loaded = false;
  bool _saving = false;
  bool _showCurrentPassword = false;
  bool _showNewPassword = false;
  String _department = 'Cochabamba';
  String _zone = '';
  bool _useRadiusFilter = false;
  double _radiusKm = 25;
  double? _latitude;
  double? _longitude;
  String? _message;
  bool _isError = false;

  @override
  void dispose() {
    _currentPassword.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  void _load(Map<String, dynamic> data) {
    if (_loaded) return;
    _loaded = true;
    _department = data['departamento'] is String
        ? data['departamento'] as String
        : 'Cochabamba';
    _zone = data['zonaBusqueda'] is String
        ? data['zonaBusqueda'] as String
        : (data['zona'] is String ? data['zona'] as String : '');
    final storedRadius = (data['radioBusquedaKm'] as num?)?.toDouble();
    _useRadiusFilter = storedRadius != null;
    _radiusKm = (storedRadius ?? 25).clamp(2, 100);
    _latitude = (data['busquedaLatitud'] as num?)?.toDouble();
    _longitude = (data['busquedaLongitud'] as num?)?.toDouble();
  }

  Future<void> _pickLocation() async {
    final center = bolivianDepartmentCenters[_department] ?? cochabambaCenter;
    final picked = await Navigator.of(context).push<MapLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          initialLatitude: _latitude ?? center.latitude,
          initialLongitude: _longitude ?? center.longitude,
          initialZone: _zone,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _latitude = picked.latitude;
      _longitude = picked.longitude;
      _zone = picked.zone;
      _useRadiusFilter = true;
    });
  }

  Future<void> _saveLocation() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final center = bolivianDepartmentCenters[_department] ?? cochabambaCenter;
      final lat = _useRadiusFilter ? (_latitude ?? center.latitude) : null;
      final lng = _useRadiusFilter ? (_longitude ?? center.longitude) : null;
      await _profile.update({
        'departamento': _department,
        'zonaBusqueda': _zone,
        'busquedaLatitud': lat ?? FieldValue.delete(),
        'busquedaLongitud': lng ?? FieldValue.delete(),
        'radioBusquedaKm': _useRadiusFilter
            ? _radiusKm.roundToDouble()
            : FieldValue.delete(),
      });
      if (mounted) {
        setState(() {
          _latitude = lat;
          _longitude = lng;
          _message = 'Ubicación y rango de búsqueda actualizados.';
          _isError = false;
        });
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() {
          _message = error.code == 'permission-denied'
              ? 'Las reglas de Firestore todavía no permiten guardar estas preferencias.'
              : 'No se pudo guardar. Revisa la conexión.';
          _isError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePassword() async {
    if (_saving) return;
    if (_currentPassword.text.isEmpty) {
      setState(() {
        _message = 'Introduce tu contraseña actual.';
        _isError = true;
      });
      return;
    }
    if (_newPassword.text.length < 6) {
      setState(() {
        _message = 'La nueva contraseña debe tener al menos 6 caracteres.';
        _isError = true;
      });
      return;
    }
    if (_newPassword.text != _confirmPassword.text) {
      setState(() {
        _message = 'La confirmación de la nueva contraseña no coincide.';
        _isError = true;
      });
      return;
    }
    final user = auth.currentUser;
    if (user == null || widget.email.isEmpty) return;
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final credential = EmailAuthProvider.credential(
        email: widget.email,
        password: _currentPassword.text,
      );
      await user.reauthenticateWithCredential(credential);
      await user.updatePassword(_newPassword.text);
      _currentPassword.clear();
      _newPassword.clear();
      _confirmPassword.clear();
      if (mounted) {
        setState(() {
          _message = 'Contraseña actualizada correctamente.';
          _isError = false;
        });
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        setState(() {
          _message = switch (error.code) {
            'wrong-password' || 'invalid-credential' =>
              'La contraseña actual no coincide.',
            'requires-recent-login' =>
              'Vuelve a iniciar sesión y repite el cambio.',
            _ => 'No se pudo cambiar la contraseña. Revisa tus datos.',
          };
          _isError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _signOut() async {
    if (_saving) return;
    await auth.signOut();
    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  String _initials(String fullName, String email) {
    final parts = fullName
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
    }
    if (parts.length == 1) return parts.first[0].toUpperCase();
    if (email.isNotEmpty) return email[0].toUpperCase();
    return 'U';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mi perfil')),
    body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _profile.snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const MarketplaceNotice(
            title: 'No se pudo cargar el perfil',
            icon: Icons.cloud_off_outlined,
          );
        }
        if (!snapshot.hasData) {
          return const MarketplaceNotice(
            title: 'Cargando perfil',
            loading: true,
          );
        }
        final data = snapshot.data!.data();
        if (data == null) {
          return const MarketplaceNotice(title: 'No se encontró el perfil');
        }
        _load(data);
        final fullName = [
          data['nombres'],
          data['apellidos'],
        ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' ');
        final phone = data['telefono'] is String
            ? data['telefono'] as String
            : '';

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [marketplaceEvergreen, marketplaceTeal],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: const Color(0xFFFDE68A),
                        foregroundColor: marketplaceEvergreen,
                        child: Text(
                          _initials(fullName, widget.email),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fullName.isEmpty ? 'Mi cuenta' : fullName,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(color: Colors.white),
                            ),
                            if (widget.email.isNotEmpty)
                              Text(
                                widget.email,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            const SizedBox(height: 5),
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                if (phone.isNotEmpty)
                                  Text(
                                    'Celular: $phone',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                Text(
                                  'Depto.: $_department',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.explore_outlined,
                              color: marketplaceTeal,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Ubicación y rango de búsqueda en Maps',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          initialValue: bolivianDepartments.contains(_department)
                              ? _department
                              : 'Cochabamba',
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Departamento principal',
                            prefixIcon: Icon(Icons.location_city_outlined),
                          ),
                          items: [
                            for (final department in bolivianDepartments)
                              DropdownMenuItem(
                                value: department,
                                child: Text(department),
                              ),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) => setState(() {
                                  _department = value ?? 'Cochabamba';
                                  final center =
                                      bolivianDepartmentCenters[_department];
                                  if (center != null) {
                                    _latitude = center.latitude;
                                    _longitude = center.longitude;
                                  }
                                }),
                        ),
                        const SizedBox(height: 10),
                        Card(
                          color: marketplaceCream,
                          child: ListTile(
                            leading: const Icon(
                              Icons.map_outlined,
                              color: marketplaceTeal,
                            ),
                            title: Text(
                              _zone.isEmpty
                                  ? 'Seleccionar punto en el mapa'
                                  : _zone,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              _latitude == null
                                  ? 'Toca para fijar tu ubicación de referencia.'
                                  : 'Punto configurado para calcular cercanía.',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: _saving ? null : _pickLocation,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Filtrar por rango de distancia en Maps',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            _useRadiusFilter
                                ? 'Inicio mostrará equipos a ${_radiusKm.toInt()} km (${proximityTag(_radiusKm)}).'
                                : 'Inicio mostrará todos los equipos del departamento elegido.',
                          ),
                          value: _useRadiusFilter,
                          onChanged: _saving
                              ? null
                              : (value) =>
                                    setState(() => _useRadiusFilter = value),
                        ),
                        if (_useRadiusFilter) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Rango: ${_radiusKm.toInt()} km',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Chip(
                                label: Text(proximityTag(_radiusKm)),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                          Slider(
                            value: _radiusKm.clamp(2, 100),
                            min: 2,
                            max: 100,
                            divisions: 49,
                            label: '${_radiusKm.toInt()} km',
                            onChanged: _saving
                                ? null
                                : (value) => setState(
                                    () => _radiusKm = value.roundToDouble(),
                                  ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: _saving ? null : _saveLocation,
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('Guardar ubicación y rango'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.lock_outline,
                              color: marketplaceTeal,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Cambiar contraseña',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _currentPassword,
                          enabled: !_saving,
                          obscureText: !_showCurrentPassword,
                          decoration: InputDecoration(
                            labelText: 'Contraseña actual',
                            prefixIcon: const Icon(Icons.key_outlined),
                            suffixIcon: IconButton(
                              onPressed: () => setState(
                                () => _showCurrentPassword =
                                    !_showCurrentPassword,
                              ),
                              icon: Icon(
                                _showCurrentPassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _newPassword,
                          enabled: !_saving,
                          obscureText: !_showNewPassword,
                          decoration: InputDecoration(
                            labelText: 'Nueva contraseña',
                            prefixIcon: const Icon(Icons.lock_reset_outlined),
                            suffixIcon: IconButton(
                              onPressed: () => setState(
                                () => _showNewPassword = !_showNewPassword,
                              ),
                              icon: Icon(
                                _showNewPassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _confirmPassword,
                          enabled: !_saving,
                          obscureText: !_showNewPassword,
                          decoration: const InputDecoration(
                            labelText: 'Confirmar nueva contraseña',
                            prefixIcon: Icon(Icons.check_circle_outline),
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.tonalIcon(
                          onPressed: _saving ? null : _changePassword,
                          icon: const Icon(Icons.lock_reset_outlined),
                          label: const Text('Actualizar contraseña'),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_message case final message?) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _isError
                          ? marketplaceCrimson.withValues(alpha: .1)
                          : marketplaceTeal.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      message,
                      style: TextStyle(
                        color: _isError ? marketplaceCrimson : marketplaceTeal,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                if (_saving) ...[
                  const SizedBox(height: 10),
                  const LinearProgressIndicator(),
                ],
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: marketplaceCrimson,
                    side: BorderSide(
                      color: marketplaceCrimson.withValues(alpha: .4),
                    ),
                  ),
                  onPressed: _saving ? null : _signOut,
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Cerrar sesión'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
