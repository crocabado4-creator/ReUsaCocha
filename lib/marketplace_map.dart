import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'listing.dart';
import 'listing_photo.dart';
import 'marketplace_theme.dart';

const cochabambaCenter = LatLng(-17.3935, -66.1570);

const Map<String, LatLng> bolivianDepartmentCenters = {
  'Cochabamba': LatLng(-17.3935, -66.1570),
  'La Paz': LatLng(-16.4897, -68.1193),
  'Santa Cruz': LatLng(-17.7833, -63.1821),
  'Oruro': LatLng(-17.9647, -67.1060),
  'Potosí': LatLng(-19.5836, -65.7531),
  'Chuquisaca': LatLng(-19.0196, -65.2619),
  'Tarija': LatLng(-21.5355, -64.7296),
  'Beni': LatLng(-14.8333, -64.9000),
  'Pando': LatLng(-11.0267, -68.7692),
};

double calculateDistanceKm(LatLng from, LatLng to) =>
    const Distance().as(LengthUnit.Kilometer, from, to);

String proximityTag(double km) {
  if (km <= 5) return 'Muy cerca';
  if (km <= 15) return 'Cerca';
  if (km <= 40) return 'Distancia media';
  return 'Lejos';
}

class MapLocation {
  const MapLocation({
    required this.latitude,
    required this.longitude,
    required this.zone,
  });

  final double latitude;
  final double longitude;
  final String zone;
}

class MapFilterResult {
  const MapFilterResult({
    required this.latitude,
    required this.longitude,
    required this.radiusKm,
    required this.department,
  });

  final double latitude;
  final double longitude;
  final double? radiusKm;
  final String? department;
}

class ListingMapMarker {
  const ListingMapMarker(this.listing, this.latitude, this.longitude);

  final Listing listing;
  final double latitude;
  final double longitude;
}

class MarketplaceMapPage extends StatefulWidget {
  const MarketplaceMapPage({
    super.key,
    required this.markers,
    required this.onListingTap,
    this.initialLatitude,
    this.initialLongitude,
    this.initialRadiusKm,
    this.initialDepartment,
  });

  final List<ListingMapMarker> markers;
  final ValueChanged<Listing> onListingTap;
  final double? initialLatitude;
  final double? initialLongitude;
  final double? initialRadiusKm;
  final String? initialDepartment;

  @override
  State<MarketplaceMapPage> createState() => _MarketplaceMapPageState();
}

class _MarketplaceMapPageState extends State<MarketplaceMapPage> {
  final _mapController = MapController();
  late LatLng _center;
  late double? _radiusKm;
  late String? _department;
  ListingMapMarker? _selected;

  @override
  void initState() {
    super.initState();
    _department = widget.initialDepartment;
    _radiusKm = widget.initialRadiusKm;
    _center = LatLng(
      widget.initialLatitude ??
          bolivianDepartmentCenters[_department]?.latitude ??
          cochabambaCenter.latitude,
      widget.initialLongitude ??
          bolivianDepartmentCenters[_department]?.longitude ??
          cochabambaCenter.longitude,
    );
  }

  List<ListingMapMarker> get _visibleMarkers => widget.markers.where((item) {
    if (_department != null &&
        (item.listing.department ?? 'Cochabamba') != _department) {
      return false;
    }
    if (_radiusKm case final radius?) {
      final km = calculateDistanceKm(
        _center,
        LatLng(item.latitude, item.longitude),
      );
      if (km > radius) return false;
    }
    return true;
  }).toList();

  double _zoomForRadius(double? radiusKm) {
    if (radiusKm == null) return 11.2;
    if (radiusKm <= 5) return 13.5;
    if (radiusKm <= 15) return 12.2;
    if (radiusKm <= 35) return 11.0;
    return 9.8;
  }

  void _selectDepartment(String? dept) {
    setState(() {
      _department = dept;
      _selected = null;
      if (dept != null && bolivianDepartmentCenters[dept] != null) {
        _center = bolivianDepartmentCenters[dept]!;
      }
    });
    _mapController.move(_center, _zoomForRadius(_radiusKm));
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleMarkers;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mapa · Cerca de ti'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(
                MapFilterResult(
                  latitude: _center.latitude,
                  longitude: _center.longitude,
                  radiusKm: _radiusKm,
                  department: _department,
                ),
              ),
              icon: const Icon(Icons.check, size: 18),
              label: const Text('Aplicar rango'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: const Text('Todo Bolivia'),
                          selected: _department == null,
                          onSelected: (_) => _selectDepartment(null),
                        ),
                        const SizedBox(width: 6),
                        for (final dept in bolivianDepartmentCenters.keys) ...[
                          ChoiceChip(
                            label: Text(dept),
                            selected: _department == dept,
                            onSelected: (_) => _selectDepartment(dept),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _center,
                    initialZoom: _zoomForRadius(_radiusKm),
                    onTap: (_, point) => setState(() {
                      _center = point;
                      _selected = null;
                    }),
                  ),
                  children: [
                    _openStreetMapTiles(),
                    if (_radiusKm case final radius?)
                      CircleLayer(
                        circles: [
                          CircleMarker(
                            point: _center,
                            radius: radius * 1000,
                            useRadiusInMeter: true,
                            color: marketplaceTeal.withValues(alpha: 0.14),
                            borderColor: marketplaceTeal,
                            borderStrokeWidth: 2.5,
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _center,
                          width: 44,
                          height: 44,
                          child: Container(
                            decoration: BoxDecoration(
                              color: marketplaceEvergreen,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.25),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.my_location,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                        for (final item in visible)
                          Marker(
                            point: LatLng(item.latitude, item.longitude),
                            width: 112,
                            height: 40,
                            child: GestureDetector(
                              onTap: () => setState(() => _selected = item),
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _selected?.listing.id ==
                                            item.listing.id
                                        ? marketplaceAmber
                                        : item.listing.status ==
                                              ListingStatus.sold
                                        ? const Color(0xFF4B5563)
                                        : marketplaceTeal,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.22,
                                        ),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    item.listing.status == ListingStatus.sold
                                        ? 'Vendido'
                                        : item.listing.priceInCents != null
                                        ? 'Bs ${formatPrice(item.listing.priceInCents!)}'
                                        : 'Ver',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    SimpleAttributionLayer.singleLink(
                      text: '© OpenStreetMap contributors',
                    ),
                  ],
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: Text(
                        _radiusKm == null
                            ? '${visible.length} equipos · Toca el mapa para mover tu punto'
                            : '${visible.length} equipos dentro de ${_radiusKm!.toInt()} km · Toca el mapa para mover el centro',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: marketplaceInk,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_selected case final selected?)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: _SelectedMapCard(
                      marker: selected,
                      center: _center,
                      onClose: () => setState(() => _selected = null),
                      onOpen: () => widget.onListingTap(selected.listing),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(
                top: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(Icons.radar, color: marketplaceTeal, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _radiusKm == null
                            ? 'Rango de distancia: Sin límite'
                            : 'Rango: ${_radiusKm!.toInt()} km (${proximityTag(_radiusKm!)})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    FilterChip(
                      label: const Text('Sin límite'),
                      selected: _radiusKm == null,
                      onSelected: (unlimited) => setState(() {
                        _radiusKm = unlimited ? null : 25;
                        _selected = null;
                      }),
                    ),
                  ],
                ),
                Slider(
                  value: (_radiusKm ?? 25).clamp(2, 100),
                  min: 2,
                  max: 100,
                  divisions: 49,
                  label: '${(_radiusKm ?? 25).toInt()} km',
                  onChanged: (value) => setState(() {
                    _radiusKm = value.roundToDouble();
                    _selected = null;
                  }),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectedMapCard extends StatelessWidget {
  const _SelectedMapCard({
    required this.marker,
    required this.center,
    required this.onClose,
    required this.onOpen,
  });

  final ListingMapMarker marker;
  final LatLng center;
  final VoidCallback onClose;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final listing = marker.listing;
    final photo = decodeListingPhoto(listing.imageUrl);
    final km = calculateDistanceKm(
      center,
      LatLng(marker.latitude, marker.longitude),
    );
    return Card(
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 68,
                height: 68,
                child: photo == null
                    ? Container(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        child: const Icon(Icons.devices_other),
                      )
                    : Image.memory(photo, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    listing.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (listing.priceInCents case final price?)
                    Text(
                      'Bs ${formatPrice(price)}',
                      style: const TextStyle(
                        color: marketplaceTeal,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  Text(
                    'A ${km.toStringAsFixed(1)} km · ${proximityTag(km)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'Cerrar vista previa',
                ),
                FilledButton(
                  onPressed: onOpen,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('Ver'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class LocationPickerPage extends StatefulWidget {
  const LocationPickerPage({
    super.key,
    this.initialLatitude,
    this.initialLongitude,
    this.initialZone = '',
  });

  final double? initialLatitude;
  final double? initialLongitude;
  final String initialZone;

  @override
  State<LocationPickerPage> createState() => _LocationPickerPageState();
}

class _LocationPickerPageState extends State<LocationPickerPage> {
  late final _zone = TextEditingController(text: widget.initialZone);
  LatLng? _point;

  @override
  void initState() {
    super.initState();
    if (widget.initialLatitude != null && widget.initialLongitude != null) {
      _point = LatLng(widget.initialLatitude!, widget.initialLongitude!);
    }
  }

  @override
  void dispose() {
    _zone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Elegir ubicación aproximada'),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilledButton.icon(
            onPressed: _point == null || _zone.text.trim().isEmpty
                ? null
                : () => Navigator.of(context).pop(
                    MapLocation(
                      latitude: _point!.latitude,
                      longitude: _point!.longitude,
                      zone: _zone.text.trim(),
                    ),
                  ),
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Guardar'),
          ),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _zone,
            maxLength: 100,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Zona o municipio',
              helperText:
                  'Elige un punto aproximado; no marques tu domicilio exacto.',
              prefixIcon: Icon(Icons.place_outlined),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        Expanded(
          child: FlutterMap(
            options: MapOptions(
              initialCenter: _point ?? cochabambaCenter,
              initialZoom: _point == null ? 11.5 : 14,
              onTap: (_, point) => setState(() => _point = point),
            ),
            children: [
              _openStreetMapTiles(),
              if (_point case final point?) ...[
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: point,
                      radius: 800,
                      useRadiusInMeter: true,
                      color: marketplaceTeal.withValues(alpha: 0.16),
                      borderColor: marketplaceTeal,
                      borderStrokeWidth: 2,
                    ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: point,
                      width: 48,
                      height: 54,
                      child: const Icon(
                        Icons.location_pin,
                        color: marketplaceTeal,
                        size: 46,
                      ),
                    ),
                  ],
                ),
              ],
              SimpleAttributionLayer.singleLink(
                text: '© OpenStreetMap contributors',
              ),
            ],
          ),
        ),
        if (_point == null)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Toca el mapa para marcar una zona aproximada.'),
          ),
      ],
    ),
  );
}

TileLayer _openStreetMapTiles() => TileLayer(
  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  userAgentPackageName: 'com.example.reusa_cocha',
  maxNativeZoom: 19,
);
