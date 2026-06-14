class ResponderTracking {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final DateTime timestamp;
  final String status; // en_route, arrived, returning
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
    return ResponderTracking(
      id: id,
      name: map['name']?.toString() ?? 'Unknown Responder',
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        (map['timestamp'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      ),
      status: map['status']?.toString() ?? 'en_route',
      vehicleType: map['vehicleType']?.toString() ?? 'fire_truck',
      contact: map['contact']?.toString(),
      reportId: map['reportId']?.toString(),
    );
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

  ResponderTracking copyWith({
    String? id,
    String? name,
    double? latitude,
    double? longitude,
    DateTime? timestamp,
    String? status,
    String? vehicleType,
    String? contact,
    String? reportId,
  }) {
    return ResponderTracking(
      id: id ?? this.id,
      name: name ?? this.name,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      timestamp: timestamp ?? this.timestamp,
      status: status ?? this.status,
      vehicleType: vehicleType ?? this.vehicleType,
      contact: contact ?? this.contact,
      reportId: reportId ?? this.reportId,
    );
  }
}