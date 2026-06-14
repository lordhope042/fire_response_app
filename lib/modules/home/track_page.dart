import 'dart:async' show StreamSubscription;
// ignore: unused_shown_name
import 'dart:math' show min, sqrt, sin, cos, atan2, pi;

import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as latlong2;
import 'package:geolocator/geolocator.dart';

class ResponderTracking {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final DateTime timestamp;
  final String status; // en_route, arrived, returning, available, busy
  final String vehicleType;
  final String? contact;
  final String? reportId;

  ResponderTracking({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.timestamp,
    this.status = 'en_route',
    this.vehicleType = 'fire_truck',
    this.contact,
    this.reportId,
  });

  factory ResponderTracking.fromMap(Map<dynamic, dynamic> map, String id) {
    try {
      // Try to get location from currentLocation field first
      double lat = 0.0;
      double lon = 0.0;
      int timestampMs = DateTime.now().millisecondsSinceEpoch;
      
      if (map['currentLocation'] != null && map['currentLocation'] is Map) {
        final location = Map<String, dynamic>.from(map['currentLocation'] as Map);
        lat = (location['latitude'] as num?)?.toDouble() ?? 0.0;
        lon = (location['longitude'] as num?)?.toDouble() ?? 0.0;
        timestampMs = (location['timestamp'] as num?)?.toInt() ?? timestampMs;
      } else {
        // Fallback to direct fields
        lat = (map['latitude'] as num?)?.toDouble() ?? 0.0;
        lon = (map['longitude'] as num?)?.toDouble() ?? 0.0;
        timestampMs = (map['timestamp'] as num?)?.toInt() ?? timestampMs;
      }

      return ResponderTracking(
        id: id,
        name: map['name']?.toString() ?? 'Unknown Responder',
        latitude: lat,
        longitude: lon,
        timestamp: DateTime.fromMillisecondsSinceEpoch(timestampMs),
        status: map['status']?.toString() ?? 'available',
        vehicleType: map['vehicleType']?.toString() ?? 'fire_truck',
        contact: map['contact']?.toString(),
        reportId: map['reportId']?.toString(),
      );
    } catch (e) {
      print('Error parsing responder $id: $e');
      return ResponderTracking(
        id: id,
        name: 'Unknown',
        latitude: 0.0,
        longitude: 0.0,
        timestamp: DateTime.now(),
        status: 'available',
        vehicleType: 'fire_truck',
      );
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'latitude': latitude,
      'longitude': longitude,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'status': status,
      'vehicleType': vehicleType,
      'contact': contact,
      'reportId': reportId,
    };
  }
}

class TrackPage extends StatefulWidget {
  final String? reportId; // Optional: Track specific report
  final bool showResponders; // Show responder tracking

  const TrackPage({
    super.key,
    this.reportId,
    this.showResponders = true,
  });

  @override
  State<TrackPage> createState() => _TrackPageState();
}

class _TrackPageState extends State<TrackPage> {
  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref();
  final Set<latlong2.LatLng> _markerPositions = {};
  final List<Map<String, dynamic>> _markerReports = [];
  final Map<String, ResponderTracking> _activeResponders = {};
  
  static const latlong2.LatLng _defaultLocation = latlong2.LatLng(9.0820, 8.6753);
  String _statusFilter = 'All';
  bool _isLoading = true;
  List<Map<String, dynamic>> _allReports = [];
  
  // Map controllers
  final MapController _mapController = MapController();
  StreamSubscription<DatabaseEvent>? _reportsSubscription;
  StreamSubscription<DatabaseEvent>? _respondersSubscription;
  
  // User location
  Position? _currentPosition;
  bool _trackingUserLocation = false;
  StreamSubscription<Position>? _positionSubscription;

  @override
  void initState() {
    super.initState();
    _requestLocationPermission();
    _loadReports();
    if (widget.showResponders) {
      _loadResponders();
    }
  }

  @override
  void dispose() {
    _reportsSubscription?.cancel();
    _respondersSubscription?.cancel();
    _positionSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  /// Request location permission for live tracking
  Future<void> _requestLocationPermission() async {
    final status = await Geolocator.checkPermission();
    if (status == LocationPermission.denied) {
      await Geolocator.requestPermission();
    }
  }

  /// Load reports from Firebase
  void _loadReports() {
    try {
      _reportsSubscription?.cancel();
      
      DatabaseReference reportsRef;
      if (widget.reportId != null) {
        // Track specific report
        reportsRef = _dbRef.child("reports").child(widget.reportId!);
        _reportsSubscription = reportsRef.onValue.listen((event) {
          _handleSingleReport(event);
        });
      } else {
        // Track all reports
        reportsRef = _dbRef.child("reports");
        _reportsSubscription = reportsRef.onValue.listen((event) {
          _handleAllReports(event);
        });
      }
    } catch (e) {
      debugPrint("Error loading reports: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _handleSingleReport(DatabaseEvent event) {
    final rawData = event.snapshot.value;
    if (rawData != null && rawData is Map<dynamic, dynamic>) {
      final report = Map<String, dynamic>.from(rawData);
      report['id'] = widget.reportId;
      
      if (mounted) {
        setState(() {
          _allReports = [report];
        });
        _filterAndDisplayMarkers();
      }
    }
  }

  void _handleAllReports(DatabaseEvent event) {
    final rawData = event.snapshot.value;
    final reports = <Map<String, dynamic>>[];

    if (rawData != null && rawData is Map<dynamic, dynamic>) {
      rawData.forEach((key, value) {
        try {
          if (value != null && value is Map<dynamic, dynamic>) {
            final report = Map<String, dynamic>.from(value);
            report['id'] = key.toString();
            reports.add(report);
          }
        } catch (e) {
          debugPrint("Error parsing report $key: $e");
        }
      });
    }

    if (mounted) {
      setState(() {
        _allReports = reports;
      });
      _filterAndDisplayMarkers();
    }
  }

  /// Load active responders
  void _loadResponders() {
    try {
      _respondersSubscription?.cancel();
      
      _respondersSubscription = _dbRef.child("responders").onValue.listen((event) {
        final rawData = event.snapshot.value;
        if (rawData != null && rawData is Map<dynamic, dynamic>) {
          final newResponders = <String, ResponderTracking>{};
          
          rawData.forEach((key, value) {
            try {
              if (value != null && value is Map<dynamic, dynamic>) {
                final responder = ResponderTracking.fromMap(
                  Map<String, dynamic>.from(value),
                  key.toString(),
                );
                
                // Only show responders that are busy/en_route
                if (responder.status == 'busy' || responder.status == 'en_route' || responder.status == 'arrived') {
                  newResponders[key.toString()] = responder;
                }
              }
            } catch (e) {
              debugPrint("Error parsing responder $key: $e");
            }
          });

          if (mounted) {
            setState(() {
              _activeResponders.clear();
              _activeResponders.addAll(newResponders);
            });
          }
        }
      });
    } catch (e) {
      debugPrint("Error loading responders: $e");
    }
  }

  /// Start tracking user location
  void _startTrackingUserLocation() async {
    try {
      final hasPermission = await _checkLocationPermission();
      if (!hasPermission) return;

      setState(() => _trackingUserLocation = true);
      
      // Get current position first
      _currentPosition = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      
      // Subscribe to position updates
      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10, // Update every 10 meters
        ),
      ).listen((Position position) {
        if (mounted) {
          setState(() {
            _currentPosition = position;
          });
          
          // Update map center if tracking is enabled
          if (_trackingUserLocation) {
            _mapController.move(
              latlong2.LatLng(position.latitude, position.longitude),
              _mapController.camera.zoom,
            );
          }
        }
      });
    } catch (e) {
      debugPrint("Error starting location tracking: $e");
      setState(() => _trackingUserLocation = false);
    }
  }

  Future<bool> _checkLocationPermission() async {
    final status = await Geolocator.checkPermission();
    if (status == LocationPermission.denied ||
        status == LocationPermission.deniedForever) {
      await Geolocator.requestPermission();
      final newStatus = await Geolocator.checkPermission();
      return newStatus == LocationPermission.always ||
             newStatus == LocationPermission.whileInUse;
    }
    return status == LocationPermission.always ||
           status == LocationPermission.whileInUse;
  }

  /// Stop tracking user location
  void _stopTrackingUserLocation() {
    _positionSubscription?.cancel();
    setState(() {
      _trackingUserLocation = false;
    });
  }

  /// Filter and display markers
  void _filterAndDisplayMarkers() {
    final newMarkerPositions = <latlong2.LatLng>{};
    final newMarkerReports = <Map<String, dynamic>>[];

    for (var report in _allReports) {
      final lat = (report["latitude"] as num?)?.toDouble();
      final lon = (report["longitude"] as num?)?.toDouble();
      final status = report["status"]?.toString() ?? "Received";

      // Apply status filter
      if (_statusFilter != 'All' && status != _statusFilter) {
        continue;
      }

      if (lat != null && lon != null) {
        final position = latlong2.LatLng(lat, lon);
        newMarkerPositions.add(position);
        newMarkerReports.add(report);
      }
    }

    if (mounted) {
      setState(() {
        _markerPositions
          ..clear()
          ..addAll(newMarkerPositions);
        _markerReports
          ..clear()
          ..addAll(newMarkerReports);
        _isLoading = false;
      });
    }
  }

  /// Parse image URLs from various formats
  List<String> _parseImageUrls(dynamic imageData) {
    if (imageData == null) return [];
    
    if (imageData is String) {
      return [imageData];
    } else if (imageData is List) {
      return imageData.map((item) => item.toString()).where((url) => url.isNotEmpty).toList();
    }
    
    return [];
  }

  /// Format timestamp
  String _formatTimestamp(dynamic timestamp) {
    if (timestamp == null) return "Unknown time";
    
    try {
      DateTime date;
      
      if (timestamp is int) {
        // Handle milliseconds timestamp
        date = DateTime.fromMillisecondsSinceEpoch(timestamp);
      } else if (timestamp is String) {
        // Try to parse ISO string
        date = DateTime.tryParse(timestamp) ?? DateTime.now();
      } else {
        return "Unknown time";
      }
      
      final now = DateTime.now();
      final difference = now.difference(date);

      if (difference.inDays > 365) {
        return DateFormat('MMM d, yyyy').format(date);
      } else if (difference.inDays > 7) {
        return DateFormat('MMM d').format(date);
      } else if (difference.inDays > 0) {
        return '${difference.inDays}d ago';
      } else if (difference.inHours > 0) {
        return '${difference.inHours}h ago';
      } else if (difference.inMinutes > 0) {
        return '${difference.inMinutes}m ago';
      } else {
        return 'Just now';
      }
    } catch (e) {
      return "Unknown time";
    }
  }

  /// Marker color based on status
  Color _getMarkerColor(String status) {
    switch (status.toLowerCase()) {
      case 'responding':
        return Colors.orange;
      case 'resolved':
        return Colors.green;
      default:
        return Colors.red;
    }
  }

  /// Get status icon
  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'responding':
        return Icons.directions_run;
      case 'resolved':
        return Icons.check_circle;
      default:
        return Icons.warning;
    }
  }

  /// Get distance between two coordinates in meters
  double _calculateDistance(
    double lat1, double lon1,
    double lat2, double lon2,
  ) {
    const earthRadius = 6371000.0; // meters
    
    final lat1Rad = _degreesToRadians(lat1);
    final lon1Rad = _degreesToRadians(lon1);
    final lat2Rad = _degreesToRadians(lat2);
    final lon2Rad = _degreesToRadians(lon2);
    
    final dLat = lat2Rad - lat1Rad;
    final dLon = lon2Rad - lon1Rad;
    
    final a = sin(dLat / 2) * sin(dLat / 2) +
            cos(lat1Rad) * cos(lat2Rad) *
            sin(dLon / 2) * sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    
    return earthRadius * c;
  }

  double _degreesToRadians(double degrees) {
    return degrees * pi / 180;
  }

  /// Show report details dialog
  void _showReportDetails(Map<String, dynamic> report, double lat, double lon) {
    final description = report["description"]?.toString() ?? "No description";
    final images = _parseImageUrls(report["imageUrls"]);
    final timestamp = _formatTimestamp(report["timestamp"]);
    final status = report["status"]?.toString() ?? "Received";
    final statusColor = _getMarkerColor(status);

    // Get assigned responders for this report
    final assignedResponders = <ResponderTracking>[];
    if (report['assignedResponders'] is Map) {
      final respondersMap = Map<String, dynamic>.from(report['assignedResponders'] as Map);
      for (final entry in respondersMap.entries) {
        try {
          final responderData = Map<String, dynamic>.from(entry.value as Map);
          responderData['id'] = entry.key;
          final responder = ResponderTracking.fromMap(responderData, entry.key);
          assignedResponders.add(responder);
        } catch (e) {
          debugPrint("Error parsing assigned responder: $e");
        }
      }
    }

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Fire Incident Details"),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Status badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: statusColor.withAlpha(50),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: statusColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _getStatusIcon(status),
                      size: 16,
                      color: statusColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      status.toUpperCase(),
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              
              // Assigned responders
              if (assignedResponders.isNotEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Assigned Responders:",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    ...assignedResponders.map((responder) {
                      return ListTile(
                        leading: Icon(
                          _getResponderIcon(responder.vehicleType),
                          color: _getResponderColor(responder.status),
                        ),
                        title: Text(responder.name),
                        subtitle: Text(
                          "Status: ${responder.status.replaceAll('_', ' ').toUpperCase()}",
                        ),
                        trailing: responder.contact != null
                            ? IconButton(
                                icon: const Icon(Icons.phone),
                                onPressed: () => _callResponder(responder.contact),
                              )
                            : null,
                      );
                    }).toList(),
                    const SizedBox(height: 16),
                  ],
                ),
              
              // Images
              if (images.isNotEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Photos:",
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 180,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: images.length,
                        itemBuilder: (_, index) => Padding(
                          padding: EdgeInsets.only(
                            right: index < images.length - 1 ? 8 : 0,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              images[index],
                              width: 250,
                              fit: BoxFit.cover,
                              loadingBuilder: (context, child, loadingProgress) {
                                if (loadingProgress == null) return child;
                                return Container(
                                  width: 250,
                                  color: Colors.grey[200],
                                  child: const Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                );
                              },
                              errorBuilder: (context, error, stackTrace) => Container(
                                width: 250,
                                color: Colors.grey[200],
                                child: const Center(
                                  child: Icon(Icons.broken_image, color: Colors.grey),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              
              // Description
              const Text(
                "Description:",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                description,
                style: const TextStyle(color: Colors.black87),
              ),
              const SizedBox(height: 16),
              
              // Time and location
              Row(
                children: [
                  const Icon(Icons.access_time, size: 16, color: Colors.grey),
                  const SizedBox(width: 8),
                  Text("Reported $timestamp"),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.location_on, size: 16, color: Colors.grey),
                  const SizedBox(width: 8),
                  Text("Location: ${lat.toStringAsFixed(4)}, ${lon.toStringAsFixed(4)}"),
                ],
              ),
              const SizedBox(height: 20),
              
              // Action buttons
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.map, size: 18),
                      label: const Text("Open in Maps"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => _openInMaps(lat, lon),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            child: const Text("Close"),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  /// Open location in maps app
  Future<void> _openInMaps(double lat, double lon) async {
    final url = Uri.parse("https://www.google.com/maps/search/?api=1&query=$lat,$lon");
    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        throw 'Could not launch URL';
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Could not open Maps app"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Show responder arrival dialog
  // ignore: unused_element
  void _showResponderArrivalDialog(String responderName, double distance) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Responder Approaching"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "$responderName is approaching the incident.",
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 10),
            Text(
              "Distance: ${distance.toStringAsFixed(1)} meters",
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.green,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              "ETA: Calculating...",
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }

  /// Check if responders are close to any incident
  // ignore: unused_element
  void _checkResponderProximity() {
    for (final report in _allReports) {
      final incidentLat = (report["latitude"] as num?)?.toDouble();
      final incidentLon = (report["longitude"] as num?)?.toDouble();
      
      if (incidentLat == null || incidentLon == null) continue;
      
      for (final responder in _activeResponders.values) {
        final distance = _calculateDistance(
          incidentLat, incidentLon,
          responder.latitude, responder.longitude,
        );
        
        // Show notification if responder is within 500 meters
        if (distance <= 500 && distance > 0) {
          debugPrint("Responder ${responder.name} is ${distance.toStringAsFixed(1)}m away");
        }
      }
    }
  }

  /// Build responder marker
  Marker _buildResponderMarker(ResponderTracking responder) {
    return Marker(
      point: latlong2.LatLng(responder.latitude, responder.longitude),
      width: 50,
      height: 50,
      child: GestureDetector(
        onTap: () => _showResponderDetails(responder),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Animated moving icon
            Icon(
              _getResponderIcon(responder.vehicleType),
              color: _getResponderColor(responder.status),
              size: 30,
            ),
            // Direction arrow if en_route
            if (responder.status == 'en_route' && _allReports.isNotEmpty)
              Transform.rotate(
                angle: _calculateBearing(
                  responder.latitude,
                  responder.longitude,
                  _allReports[0]["latitude"] ?? responder.latitude + 0.001,
                  _allReports[0]["longitude"] ?? responder.longitude + 0.001,
                ),
                child: const Icon(
                  Icons.arrow_upward,
                  color: Colors.red,
                  size: 16,
                ),
              ),
            // Name badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(50),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Text(
                responder.name.split(' ').first,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Calculate bearing between two points in radians
  double _calculateBearing(double lat1, double lon1, double lat2, double lon2) {
    final lat1Rad = _degreesToRadians(lat1);
    final lat2Rad = _degreesToRadians(lat2);
    final lon1Rad = _degreesToRadians(lon1);
    final lon2Rad = _degreesToRadians(lon2);

    final y = sin(lon2Rad - lon1Rad) * cos(lat2Rad);
    final x = cos(lat1Rad) * sin(lat2Rad) -
            sin(lat1Rad) * cos(lat2Rad) * cos(lon2Rad - lon1Rad);
    
    final bearing = atan2(y, x);
    return _radiansToDegrees(bearing);
  }

  double _radiansToDegrees(double radians) {
    return radians * 180 / pi;
  }

  IconData _getResponderIcon(String vehicleType) {
    switch (vehicleType) {
      case 'fire_truck':
        return Icons.fire_truck;
      case 'ambulance':
        return Icons.local_hospital;
      case 'police_car':
        return Icons.local_police;
      default:
        return Icons.directions_car;
    }
  }

  Color _getResponderColor(String status) {
    switch (status) {
      case 'en_route':
        return Colors.orange;
      case 'arrived':
        return Colors.green;
      case 'returning':
        return Colors.blue;
      case 'busy':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  /// Show responder details
  void _showResponderDetails(ResponderTracking responder) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(responder.name),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(
                leading: Icon(_getResponderIcon(responder.vehicleType)),
                title: const Text("Vehicle Type"),
                subtitle: Text(responder.vehicleType.replaceAll('_', ' ').toUpperCase()),
              ),
              ListTile(
                leading: const Icon(Icons.location_on),
                title: const Text("Current Location"),
                subtitle: Text("${responder.latitude.toStringAsFixed(4)}, "
                             "${responder.longitude.toStringAsFixed(4)}"),
              ),
              ListTile(
                leading: const Icon(Icons.access_time),
                title: const Text("Last Update"),
                subtitle: Text(DateFormat('hh:mm a').format(responder.timestamp)),
              ),
              ListTile(
                leading: const Icon(Icons.star),
                title: const Text("Status"),
                subtitle: Text(
                  responder.status.replaceAll('_', ' ').toUpperCase(),
                  style: TextStyle(
                    color: _getResponderColor(responder.status),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (responder.contact != null)
                ListTile(
                  leading: const Icon(Icons.phone),
                  title: const Text("Contact"),
                  subtitle: Text(responder.contact!),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
          if (responder.contact != null)
            ElevatedButton(
              onPressed: () => _callResponder(responder.contact),
              child: const Text("Call"),
            ),
        ],
      ),
    );
  }

  void _callResponder(String? phoneNumber) async {
    if (phoneNumber == null) return;
    
    final url = Uri.parse('tel:$phoneNumber');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    }
  }

  /// Build polyline between responder and incident
  Polyline _buildRoutePolyline(
    double startLat, double startLon,
    double endLat, double endLon,
  ) {
    return Polyline(
      points: [
        latlong2.LatLng(startLat, startLon),
        latlong2.LatLng(endLat, endLon),
      ],
      color: Colors.blue.withOpacity(0.5),
      strokeWidth: 3,
    );
  }

  /// Status filter dropdown
  Widget _buildFilterDropdown() {
    const statuses = ['All', 'Received', 'Responding', 'Resolved'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(25),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(25),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: DropdownButton<String>(
        value: _statusFilter,
        underline: const SizedBox(),
        icon: const Icon(Icons.filter_list, color: Colors.redAccent),
        items: statuses.map((s) {
          return DropdownMenuItem<String>(
            value: s,
            child: Text(
              s,
              style: const TextStyle(fontSize: 14),
            ),
          );
        }).toList(),
        onChanged: (value) {
          if (value != null && value != _statusFilter) {
            setState(() {
              _statusFilter = value;
              _isLoading = true;
            });
            _filterAndDisplayMarkers();
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Live Fire Incident Tracking"),
        backgroundColor: Colors.redAccent,
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16.0),
            child: _buildFilterDropdown(),
          ),
        ],
      ),
      body: _buildMapBody(),
      floatingActionButton: _buildTrackingControls(),
    );
  }

  Widget _buildMapBody() {
    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _defaultLocation,
            initialZoom: 6.0,
            maxZoom: 18.0,
            minZoom: 3.0,
            onTap: (tapPosition, point) {
              // Find the nearest marker
              double minDistance = double.infinity;
              Map<String, dynamic>? nearestReport;
              latlong2.LatLng? nearestPosition;
              
              for (int i = 0; i < _markerPositions.length; i++) {
                final position = _markerPositions.elementAt(i);
                final report = _markerReports[i];
                
                // Calculate distance between tap and marker
                final distance = _calculateSimpleDistance(
                  point.latitude,
                  point.longitude,
                  position.latitude,
                  position.longitude,
                );
                
                if (distance < minDistance) {
                  minDistance = distance;
                  nearestReport = report;
                  nearestPosition = position;
                }
              }
              
              // If a marker is nearby (within 0.1 degrees ~ 11km), show details
              if (nearestReport != null && nearestPosition != null && minDistance < 0.1) {
                _showReportDetails(
                  nearestReport,
                  nearestPosition.latitude,
                  nearestPosition.longitude,
                );
              }
            },
          ),
          children: [
            // OpenStreetMap tiles
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.fire_response_app',
            ),
            
            // Draw routes from responders to incidents
            if (widget.showResponders && _activeResponders.isNotEmpty)
              PolylineLayer(
                polylines: _buildAllRoutes(),
              ),
            
            // Incident markers
            MarkerLayer(
              markers: _buildIncidentMarkers(),
            ),
            
            // Responder markers
            if (widget.showResponders)
              MarkerLayer(
                markers: _buildResponderMarkers(),
              ),
            
            // User location marker
            if (_currentPosition != null)
              MarkerLayer(
                markers: [
                  Marker(
                    point: latlong2.LatLng(
                      _currentPosition!.latitude,
                      _currentPosition!.longitude,
                    ),
                    width: 40,
                    height: 40,
                    child: const Icon(
                      Icons.person_pin_circle,
                      color: Colors.blue,
                      size: 40,
                    ),
                  ),
                ],
              ),
          ],
        ),
        
        if (_isLoading)
          const Center(
            child: CircularProgressIndicator(
              color: Colors.redAccent,
            ),
          ),
        
        if (!_isLoading && _markerPositions.isEmpty)
          Center(
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(229),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.location_off,
                    size: 60,
                    color: Colors.grey,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _statusFilter == 'All'
                        ? "No fire reports available"
                        : "No '$_statusFilter' reports",
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    "Try changing the filter or check back later",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            ),
          ),
        
        // Status panel
        Positioned(
          top: 20,
          left: 20,
          right: 20,
          child: _buildStatusPanel(),
        ),
        
        // Map controls
        Positioned(
          bottom: 20,
          right: 20,
          child: Column(
            children: [
              // Zoom controls
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(50),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    _buildMapControlButton(
                      icon: Icons.add,
                      onPressed: () {
                        final currentZoom = _mapController.camera.zoom;
                        _mapController.move(_mapController.camera.center, currentZoom + 1);
                      },
                    ),
                    Container(
                      height: 1,
                      color: Colors.grey[300],
                    ),
                    _buildMapControlButton(
                      icon: Icons.remove,
                      onPressed: () {
                        final currentZoom = _mapController.camera.zoom;
                        _mapController.move(_mapController.camera.center, currentZoom - 1);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              
              // Legend
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(229),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(25),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Status Legend:",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildLegendItem("Received", Colors.red),
                    _buildLegendItem("Responding", Colors.orange),
                    _buildLegendItem("Resolved", Colors.green),
                    if (widget.showResponders) ...[
                      const SizedBox(height: 8),
                      _buildLegendItem("Responder En Route", Colors.blue),
                      _buildLegendItem("Responder Arrived", Colors.green),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        
        // Current location button
        Positioned(
          bottom: 20,
          left: 20,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(50),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: IconButton(
              icon: const Icon(Icons.my_location, color: Colors.redAccent),
              onPressed: () {
                if (_currentPosition != null) {
                  _mapController.move(
                    latlong2.LatLng(
                      _currentPosition!.latitude,
                      _currentPosition!.longitude,
                    ),
                    15.0,
                  );
                } else {
                  _mapController.move(_defaultLocation, 6.0);
                }
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMapControlButton({
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: IconButton(
        icon: Icon(icon, size: 20),
        onPressed: onPressed,
        color: Colors.redAccent,
        padding: EdgeInsets.zero,
      ),
    );
  }

  Widget _buildLegendItem(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(fontSize: 11),
          ),
        ],
      ),
    );
  }

  /// Calculate simple distance between two coordinates in degrees
  double _calculateSimpleDistance(double lat1, double lon1, double lat2, double lon2) {
    final dx = lat1 - lat2;
    final dy = lon1 - lon2;
    return sqrt(dx * dx + dy * dy);
  }

  List<Marker> _buildIncidentMarkers() {
    return _markerPositions.map((position) {
      final index = _markerPositions.toList().indexOf(position);
      final report = index < _markerReports.length ? _markerReports[index] : null;
      final status = report?["status"]?.toString() ?? "Received";
      final statusColor = _getMarkerColor(status);
      
      return Marker(
        point: position,
        width: 40,
        height: 40,
        child: GestureDetector(
          onTap: () {
            if (report != null) {
              _showReportDetails(report, position.latitude, position.longitude);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Fire icon with pulse animation
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withAlpha(76),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                    BoxShadow(
                      color: statusColor.withOpacity(0.5),
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.local_fire_department,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              // Distance to nearest responder
              if (widget.showResponders && _activeResponders.isNotEmpty)
                _buildDistanceBadge(position, report),
            ],
          ),
        ),
      );
    }).toList();
  }

  Widget _buildDistanceBadge(latlong2.LatLng position, Map<String, dynamic>? report) {
    double nearestDistance = double.infinity;
    // ignore: unused_local_variable
    String nearestResponder = '';
    
    for (final responder in _activeResponders.values) {
      final distance = _calculateDistance(
        position.latitude, position.longitude,
        responder.latitude, responder.longitude,
      );
      
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearestResponder = responder.name;
      }
    }
    
    if (nearestDistance < 10000) { // Show if within 10km
      return Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(50),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Text(
          nearestDistance < 1000
              ? '${nearestDistance.toStringAsFixed(0)}m'
              : '${(nearestDistance / 1000).toStringAsFixed(1)}km',
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.bold,
            color: Colors.green,
          ),
        ),
      );
    }
    
    return const SizedBox.shrink();
  }

  List<Marker> _buildResponderMarkers() {
    return _activeResponders.values
        .map((responder) => _buildResponderMarker(responder))
        .toList();
  }

  List<Polyline> _buildAllRoutes() {
    final polylines = <Polyline>[];
    
    for (final report in _allReports) {
      final incidentLat = (report["latitude"] as num?)?.toDouble();
      final incidentLon = (report["longitude"] as num?)?.toDouble();
      
      if (incidentLat == null || incidentLon == null) continue;
      
      for (final responder in _activeResponders.values) {
        // Only draw route if responder is en_route
        if (responder.status == 'en_route') {
          polylines.add(_buildRoutePolyline(
            responder.latitude, responder.longitude,
            incidentLat, incidentLon,
          ));
        }
      }
    }
    
    return polylines;
  }

  Widget _buildStatusPanel() {
    return Card(
      elevation: 4,
      child: Container(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "Live Tracking",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                Row(
                  children: [
                    Icon(
                      Icons.circle,
                      color: _trackingUserLocation ? Colors.green : Colors.grey,
                      size: 12,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _trackingUserLocation ? "Live" : "Offline",
                      style: TextStyle(
                        color: _trackingUserLocation ? Colors.green : Colors.grey,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _buildStatItem(
                  _allReports.length.toString(),
                  "Incidents",
                ),
                const SizedBox(width: 20),
                _buildStatItem(
                  _activeResponders.length.toString(),
                  "Responders",
                ),
                const SizedBox(width: 20),
                if (_currentPosition != null)
                  _buildStatItem(
                    "You",
                    "Online",
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(String value, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.redAccent,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.grey,
          ),
        ),
      ],
    );
  }

  Widget _buildTrackingControls() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FloatingActionButton(
          heroTag: 'tracking_toggle',
          onPressed: () {
            if (_trackingUserLocation) {
              _stopTrackingUserLocation();
            } else {
              _startTrackingUserLocation();
            }
          },
          backgroundColor: _trackingUserLocation ? Colors.green : Colors.redAccent,
          child: Icon(
            _trackingUserLocation ? Icons.location_on : Icons.location_off,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: 10),
        if (widget.showResponders)
          FloatingActionButton(
            heroTag: 'refresh_responders',
            onPressed: _loadResponders,
            backgroundColor: Colors.orange,
            child: const Icon(Icons.refresh, color: Colors.white),
          ),
      ],
    );
  }
}