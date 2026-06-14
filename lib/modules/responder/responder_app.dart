import 'dart:async' show StreamSubscription;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:firebase_database/firebase_database.dart';

class ResponderApp extends StatefulWidget {
  final String responderId;
  final String responderName;
  final String vehicleType;

  const ResponderApp({
    super.key,
    required this.responderId,
    required this.responderName,
    required this.vehicleType,
  });

  @override
  State<ResponderApp> createState() => _ResponderAppState();
}

class _ResponderAppState extends State<ResponderApp> {
  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref();
  Position? _currentPosition;
  bool _isTracking = false;
  StreamSubscription<Position>? _positionSubscription;
  String _currentStatus = 'available';
  String? _assignedReportId;

  @override
  void initState() {
    super.initState();
    _initializeResponder();
  }

  @override
  void dispose() {
    _stopTracking();
    super.dispose();
  }

  void _initializeResponder() async {
    // Register responder in Firebase
    await _dbRef.child('responders').child(widget.responderId).set({
      'name': widget.responderName,
      'vehicleType': widget.vehicleType,
      'status': _currentStatus,
      'lastUpdate': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> _startTracking() async {
    try {
      final hasPermission = await _checkLocationPermission();
      if (!hasPermission) return;

      setState(() => _isTracking = true);
      
      // Get initial position
      _currentPosition = await Geolocator.getCurrentPosition(
        // ignore: deprecated_member_use
        desiredAccuracy: LocationAccuracy.best,
      );
      
      // Start location updates
      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 5, // Update every 5 meters
        ),
      ).listen((Position position) {
        _updateLocation(position);
      });

      // Update status to "busy"
      await _updateStatus('busy');
      
    } catch (e) {
      debugPrint("Error starting tracking: $e");
      setState(() => _isTracking = false);
    }
  }

  void _stopTracking() {
    _positionSubscription?.cancel();
    setState(() => _isTracking = false);
    _updateStatus('available');
  }

  Future<void> _updateLocation(Position position) async {
    _currentPosition = position;
    
    // Update in Firebase
    await _dbRef.child('responders').child(widget.responderId).update({
      'currentLocation': {
        'latitude': position.latitude,
        'longitude': position.longitude,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      },
      'lastUpdate': DateTime.now().millisecondsSinceEpoch,
    });
    
    // If assigned to a report, update report with responder location
    if (_assignedReportId != null) {
      await _dbRef.child('reports').child(_assignedReportId!).update({
        'assignedResponders.${widget.responderId}': {
          'name': widget.responderName,
          'latitude': position.latitude,
          'longitude': position.longitude,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
          'status': 'en_route',
          'vehicleType': widget.vehicleType,
        },
      });
    }
  }

  Future<void> _updateStatus(String status) async {
    _currentStatus = status;
    await _dbRef.child('responders').child(widget.responderId).update({
      'status': status,
    });
  }

  // ignore: unused_element
  Future<void> _assignToReport(String reportId) async {
    _assignedReportId = reportId;
    await _dbRef.child('reports').child(reportId).update({
      'status': 'Responding',
      'assignedResponders.${widget.responderId}': {
        'name': widget.responderName,
        'latitude': _currentPosition?.latitude ?? 0,
        'longitude': _currentPosition?.longitude ?? 0,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'status': 'en_route',
        'vehicleType': widget.vehicleType,
      },
    });
    
    _updateStatus('busy');
  }

  Future<void> _markAsArrived() async {
    if (_assignedReportId != null) {
      await _dbRef.child('reports').child(_assignedReportId!).update({
        'assignedResponders.${widget.responderId}.status': 'arrived',
      });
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.responderName} - Responder'),
        backgroundColor: Colors.orange,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status Card
            Card(
              child: ListTile(
                leading: Icon(
                  _isTracking ? Icons.location_on : Icons.location_off,
                  color: _isTracking ? Colors.green : Colors.red,
                ),
                title: Text('Status: ${_currentStatus.toUpperCase()}'),
                subtitle: Text(_isTracking ? 'Live tracking active' : 'Tracking inactive'),
                trailing: Switch(
                  value: _isTracking,
                  onChanged: (value) {
                    if (value) {
                      _startTracking();
                    } else {
                      _stopTracking();
                    }
                  },
                ),
              ),
            ),
            
            // Location Info
            if (_currentPosition != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.gps_fixed),
                  title: const Text('Current Location'),
                  subtitle: Text(
                    '${_currentPosition!.latitude.toStringAsFixed(6)}, '
                    '${_currentPosition!.longitude.toStringAsFixed(6)}',
                  ),
                ),
              ),
            
            // Assigned Report
            if (_assignedReportId != null)
              Card(
                color: Colors.orange[50],
                child: ListTile(
                  leading: const Icon(Icons.assignment, color: Colors.orange),
                  title: const Text('Assigned Incident'),
                  subtitle: Text('Report ID: ${_assignedReportId!}'),
                  trailing: ElevatedButton(
                    onPressed: _markAsArrived,
                    child: const Text('Mark Arrived'),
                  ),
                ),
              ),
            
            // Actions
            const SizedBox(height: 20),
            const Text(
              'Quick Actions:',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.directions_car, size: 20),
                  label: const Text('En Route'),
                  onPressed: () => _updateStatus('en_route'),
                  backgroundColor: Colors.orange[100],
                ),
                ActionChip(
                  avatar: const Icon(Icons.check_circle, size: 20),
                  label: const Text('Arrived'),
                  onPressed: _markAsArrived,
                  backgroundColor: Colors.green[100],
                ),
                ActionChip(
                  avatar: const Icon(Icons.arrow_back, size: 20),
                  label: const Text('Returning'),
                  onPressed: () => _updateStatus('returning'),
                  backgroundColor: Colors.blue[100],
                ),
              ],
            ),
            
            // Emergency Contacts
            const SizedBox(height: 30),
            const Text(
              'Emergency Contacts:',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            ListTile(
              leading: const Icon(Icons.phone, color: Colors.red),
              title: const Text('Fire Department HQ'),
              subtitle: const Text('+234-XXX-XXXX'),
              trailing: IconButton(
                icon: const Icon(Icons.call),
                onPressed: () => _makeCall('+234XXXXXXXXXX'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _makeCall(String phoneNumber) async {
    // Implement call functionality
  }
}