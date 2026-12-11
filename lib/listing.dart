import 'package:cloud_firestore/cloud_firestore.dart';

enum ListingStatus {
  pending('Pendiente'),
  correctionsRequested('Requiere correcciones'),
  rejected('Rechazado'),
  approved('Aprobado'),
  removed('Retirado por el SuperUsuario'),
  withdrawn('Retirado por el vendedor'),
  reserved('Reservado'),
  paused('En pausa'),
  sold('Vendido');

  const ListingStatus(this.label);
  final String label;
}

const categories = [
  'Herramientas',
  'Electrónica',
  'Electrodomésticos',
  'Otros',
];
const conditions = ['Nuevo', 'Como nuevo', 'Bueno', 'Aceptable'];
const bolivianDepartments = [
  'Cochabamba', 'La Paz', 'Santa Cruz', 'Oruro', 'Potosí', 'Chuquisaca',
  'Tarija', 'Beni', 'Pando',
];

int? parsePrice(String value) {
  final match = RegExp(
    r'^([0-9]{1,7})(?:[.,]([0-9]{1,2}))?$',
  ).firstMatch(value.trim());
  if (match == null) return null;
  final cents =
      int.parse(match[1]!) * 100 + int.parse((match[2] ?? '').padRight(2, '0'));
  return cents > 0 ? cents : null;
}

String formatPrice(int cents) =>
    '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')}';

class ListingDraft {
  const ListingDraft({required this.publicFields, required this.privateFields});

  final Map<String, Object> publicFields;
  final Map<String, Object> privateFields;
}

class Listing {
  Listing(this.id, Map<String, dynamic> data)
    : sellerId = _field<String>(data, 'propietarioUid'),
      title = _field<String>(data, 'titulo') ?? 'Equipo',
      category = _field<String>(data, 'categoria'),
      brand = _field<String>(data, 'marca'),
      model = _field<String>(data, 'modelo'),
      description = _field<String>(data, 'descripcion') ?? '',
      condition =
          _field<String>(data, 'condicion') ??
          _field<String>(data, 'estadoEquipo'),
      priceInCents = _field<int>(data, 'precioCentavos') ?? _legacyPrice(data),
      location = _field<String>(data, 'ubicacion'),
      department = _field<String>(data, 'departamento'),
      latitude = _field<num>(data, 'latitud')?.toDouble(),
      longitude = _field<num>(data, 'longitud')?.toDouble(),
      imageUrl = _field<String>(data, 'imagenURL'),
      createdAt = _field<Timestamp>(data, 'creadoEn')?.toDate(),
      updatedAt = _field<Timestamp>(data, 'actualizadoEn')?.toDate(),
      reviewedAt = _field<Timestamp>(data, 'revisadoEn')?.toDate(),
      status = ListingStatus.values.asNameMap()[data['estado']],
      reviewReason = _field<String>(data, 'motivoRevision');

  final String id;
  final String? sellerId;
  final String title;
  final String? category;
  final String? brand;
  final String? model;
  final String description;
  final String? condition;
  final int? priceInCents;
  final String? location;
  final String? department;
  final double? latitude;
  final double? longitude;
  final String? imageUrl;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? reviewedAt;
  final ListingStatus? status;
  final String? reviewReason;
}

T? _field<T>(Map<String, dynamic> data, String name) {
  final value = data[name];
  return value is T ? value : null;
}

int? _legacyPrice(Map<String, dynamic> data) {
  final wholeBolivianos = _field<int>(data, 'precio');
  return wholeBolivianos != null &&
          wholeBolivianos > 0 &&
          wholeBolivianos <= 9999999
      ? wholeBolivianos * 100
      : null;
}
