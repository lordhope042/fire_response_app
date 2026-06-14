import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';

class ResponderHomePage extends StatefulWidget {
  const ResponderHomePage({super.key});

  @override
  State<ResponderHomePage> createState() => _ResponderHomePageState();
}

class _ResponderHomePageState extends State<ResponderHomePage> {
  int _selectedIndex = 0;
  bool notificationsEnabled = true;
  // ignore: unused_field
  bool _isLoadingProfile = true;
  bool _isLiveTracking = false;
  Map<String, dynamic> _userProfile = {};
  
  // Firebase references
  final DatabaseReference _alertsRef = FirebaseDatabase.instance.ref('alerts');
  final DatabaseReference _reportsRef = FirebaseDatabase.instance.ref('reports');
  final DatabaseReference _usersRef = FirebaseDatabase.instance.ref('users');
  final DatabaseReference _respondersRef = FirebaseDatabase.instance.ref('responders');
  final User _currentUser = FirebaseAuth.instance.currentUser!;
  
  // Location tracking
  Position? _currentPosition;
  StreamSubscription<Position>? _positionSubscription;
  Timer? _locationUpdateTimer;

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
    _requestLocationPermission();
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _locationUpdateTimer?.cancel();
    super.dispose();
  }

  Future<void> _requestLocationPermission() async {
    final status = await Geolocator.checkPermission();
    if (status == LocationPermission.denied) {
      await Geolocator.requestPermission();
    }
  }

  Future<void> _loadUserProfile() async {
    try {
      final snapshot = await _usersRef.child(_currentUser.uid).get();
      if (snapshot.exists) {
        setState(() {
          _userProfile = Map<String, dynamic>.from(snapshot.value as Map);
          _isLoadingProfile = false;
        });
        // Initialize responder in responders node
        await _initializeResponderProfile();
      } else {
        setState(() => _isLoadingProfile = false);
      }
    } catch (e) {
      setState(() => _isLoadingProfile = false);
      debugPrint('Error loading profile: $e');
    }
  }

  Future<void> _initializeResponderProfile() async {
    try {
      await _respondersRef.child(_currentUser.uid).set({
        'name': _userName,
        'email': _userEmail,
        'phone': _userPhone,
        'status': 'available',
        'vehicleType': _userProfile['vehicleType'] ?? 'fire_truck',
        'createdAt': DateTime.now().millisecondsSinceEpoch,
        'lastUpdate': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (e) {
      debugPrint('Error initializing responder profile: $e');
    }
  }

  Future<void> _startLiveTracking() async {
    try {
      final hasPermission = await Geolocator.checkPermission();
      if (hasPermission != LocationPermission.always && 
          hasPermission != LocationPermission.whileInUse) {
        await Geolocator.requestPermission();
        return;
      }

      setState(() => _isLiveTracking = true);
      
      // Get initial position
      _currentPosition = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      
      // Start location updates
      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 10, // Update every 10 meters
        ),
      ).listen((Position position) {
        _updateResponderLocation(position);
      });

      // Update responder status
      await _updateResponderStatus('busy');
      
      // Start timer for periodic updates
      _locationUpdateTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
        if (_currentPosition != null) {
          _updateResponderLocation(_currentPosition!);
        }
      });

    } catch (e) {
      debugPrint("Error starting live tracking: $e");
      setState(() => _isLiveTracking = false);
    }
  }

  Future<void> _stopLiveTracking() async {
    _positionSubscription?.cancel();
    _locationUpdateTimer?.cancel();
    setState(() => _isLiveTracking = false);
    await _updateResponderStatus('available');
  }

  Future<void> _updateResponderLocation(Position position) async {
    _currentPosition = position;
    
    try {
      await _respondersRef.child(_currentUser.uid).update({
        'currentLocation': {
          'latitude': position.latitude,
          'longitude': position.longitude,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        },
        'lastUpdate': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (e) {
      debugPrint('Error updating location: $e');
    }
  }

  Future<void> _updateResponderStatus(String status) async {
    try {
      await _respondersRef.child(_currentUser.uid).update({
        'status': status,
        'lastUpdate': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (e) {
      debugPrint('Error updating status: $e');
    }
  }

  String get _userName => _userProfile['name'] ?? 
                        _currentUser.displayName ?? 
                        _currentUser.email?.split('@').first ?? 
                        'Responder';

  String get _userEmail => _currentUser.email ?? 'No email';
  String get _userPhone => _userProfile['phone'] ?? 'Not set';
  String get _vehicleType => _userProfile['vehicleType'] ?? 'fire_truck';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: _buildBody(),
      bottomNavigationBar: _buildBottomNavBar(),
      floatingActionButton: _buildLiveTrackingFAB(),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "🚒 Responder Dashboard",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (_isLiveTracking)
            Text(
              "Live Tracking • ON",
              style: TextStyle(
                fontSize: 12,
                color: Colors.green.shade100,
              ),
            ),
        ],
      ),
      backgroundColor: Colors.redAccent,
      centerTitle: true,
      elevation: 2,
      actions: [
        IconButton(
          icon: Icon(_isLiveTracking ? Icons.location_on : Icons.location_off, size: 22),
          tooltip: _isLiveTracking ? "Stop Tracking" : "Start Tracking",
          onPressed: () {
            if (_isLiveTracking) {
              _stopLiveTracking();
            } else {
              _startLiveTracking();
            }
          },
        ),
        IconButton(
          icon: const Icon(Icons.call, size: 22),
          tooltip: "Emergency Call",
          onPressed: _callEmergency,
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          onSelected: (value) {
            if (value == 'logout') _logout();
            if (value == 'notifications') _showNotifications();
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'notifications',
              child: Row(
                children: [
                  Icon(Icons.notifications, size: 20),
                  SizedBox(width: 8),
                  Text('Notifications'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'logout',
              child: Row(
                children: [
                  Icon(Icons.logout, size: 20, color: Colors.red),
                  SizedBox(width: 8),
                  Text('Logout', style: TextStyle(color: Colors.red)),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBody() {
    final tabs = [
      _buildDashboardTab(),
      _buildActiveIncidentsTab(),
      _buildAssignedReportsTab(),
      _buildProfileTab(),
    ];

    return IndexedStack(
      index: _selectedIndex,
      children: tabs,
    );
  }

  // ---------------- DASHBOARD TAB ----------------
  Widget _buildDashboardTab() {
    return RefreshIndicator(
      onRefresh: () async {
        await _loadUserProfile();
        setState(() {});
      },
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Welcome Card with Status
            _buildWelcomeCard(),
            const SizedBox(height: 20),
            
            // Live Tracking Status
            _buildTrackingStatusCard(),
            const SizedBox(height: 20),
            
            // Quick Stats
            StreamBuilder<DatabaseEvent>(
              stream: _alertsRef.onValue,
              builder: (context, snapshot) {
                return StreamBuilder<DatabaseEvent>(
                  stream: _reportsRef.onValue,
                  builder: (context, reportsSnapshot) {
                    final stats = _calculateStats(snapshot as DatabaseEvent?, reportsSnapshot as DatabaseEvent?);
                    return _buildStatsGrid(stats);
                  },
                );
              },
            ),
            
            const SizedBox(height: 24),
            
            // Quick Actions
            _buildQuickActions(),
            
            const SizedBox(height: 24),
            
            // Recent Active Incidents
            _buildRecentIncidentsPreview(),
          ],
        ),
      ),
    );
  }

  Widget _buildWelcomeCard() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.redAccent,
              _isLiveTracking ? Colors.green : Colors.orangeAccent
            ],
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(32),
              ),
              child: Center(
                child: _getVehicleIcon(_vehicleType),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Welcome, $_userName!",
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _getStatusMessage(),
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withOpacity(0.9),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_currentPosition != null) ...[
                    Text(
                      "📍 ${_currentPosition!.latitude.toStringAsFixed(4)}, ${_currentPosition!.longitude.toStringAsFixed(4)}",
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withOpacity(0.8),
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    "🕒 ${DateFormat('EEEE, MMMM d • HH:mm').format(DateTime.now())}",
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withOpacity(0.8),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _getVehicleIcon(String vehicleType) {
    final icon = _vehicleType == 'ambulance' ? Icons.local_hospital :
                _vehicleType == 'police_car' ? Icons.local_police :
                Icons.fire_truck;
    
    return Icon(icon, size: 32, color: Colors.white);
  }

  String _getStatusMessage() {
    if (_isLiveTracking) {
      return "Live tracking active • Ready to respond";
    } else if (_currentPosition != null) {
      return "Location available • Tap to start tracking";
    }
    return "Tap location button to start live tracking";
  }

  Widget _buildTrackingStatusCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: _isLiveTracking ? Colors.green : Colors.grey.shade300,
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              _isLiveTracking ? Icons.location_on : Icons.location_off,
              color: _isLiveTracking ? Colors.green : Colors.grey,
              size: 32,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _isLiveTracking ? "Live Tracking Active" : "Tracking Inactive",
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isLiveTracking 
                      ? "Your location is being shared with dispatch"
                      : "Start live tracking to share your location",
                    style: const TextStyle(
                      fontSize: 13,
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: _isLiveTracking,
              activeThumbColor: Colors.green,
              onChanged: (value) {
                if (value) {
                  _startLiveTracking();
                } else {
                  _stopLiveTracking();
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Map<String, int> _calculateStats(DatabaseEvent? alertsSnapshot, DatabaseEvent? reportsSnapshot) {
    int activeAlerts = 0;
    int assignedReports = 0;
    int pendingTasks = 0;
    int resolvedReports = 0;

    if (alertsSnapshot?.snapshot.value != null) {
      final alertsMap = Map<String, dynamic>.from(alertsSnapshot!.snapshot.value as Map);
      activeAlerts = alertsMap.values.where((alert) => alert['status'] == 'active').length;
    }

    if (reportsSnapshot?.snapshot.value != null) {
      final reportsMap = Map<String, dynamic>.from(reportsSnapshot!.snapshot.value as Map);
      assignedReports = reportsMap.values
          .where((report) => report['responderId'] == _currentUser.uid)
          .length;
      
      pendingTasks = reportsMap.values
          .where((report) => report['responderId'] == _currentUser.uid && 
                           (report['status'] == 'pending' || report['status'] == 'in-progress'))
          .length;
      
      resolvedReports = reportsMap.values
          .where((report) => report['responderId'] == _currentUser.uid && 
                           report['status'] == 'resolved')
          .length;
    }

    return {
      'activeAlerts': activeAlerts,
      'assignedReports': assignedReports,
      'pendingTasks': pendingTasks,
      'resolvedReports': resolvedReports,
    };
  }

  Widget _buildStatsGrid(Map<String, int> stats) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 1.2,
      children: [
        _buildStatCard(
          "Active Incidents",
          stats['activeAlerts']!,
          Icons.warning_amber,
          Colors.redAccent,
          () => setState(() => _selectedIndex = 1),
        ),
        _buildStatCard(
          "Assigned Reports",
          stats['assignedReports']!,
          Icons.assignment,
          Colors.blueAccent,
          () => setState(() => _selectedIndex = 2),
        ),
        _buildStatCard(
          "Pending Tasks",
          stats['pendingTasks']!,
          Icons.pending_actions,
          Colors.orangeAccent,
          () => setState(() => _selectedIndex = 2),
        ),
        _buildStatCard(
          "Resolved",
          stats['resolvedReports']!,
          Icons.check_circle,
          Colors.green,
          () => setState(() => _selectedIndex = 2),
        ),
      ],
    );
  }

  Widget _buildStatCard(String title, int count, IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(height: 12),
              Text(
                count.toString(),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Quick Actions",
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _buildActionButton(
                  "Live Map",
                  Icons.map,
                  Colors.blue,
                  _navigateToLiveMap,
                ),
                _buildActionButton(
                  "Active Incidents",
                  Icons.warning,
                  Colors.red,
                  () => setState(() => _selectedIndex = 1),
                ),
                _buildActionButton(
                  "Update Status",
                  Icons.update,
                  Colors.orange,
                  _showStatusUpdateDialog,
                ),
                _buildActionButton(
                  "Emergency",
                  Icons.call,
                  Colors.green,
                  _callEmergency,
                ),
                _buildActionButton(
                  "My Location",
                  Icons.my_location,
                  Colors.purple,
                  _showMyLocation,
                ),
                _buildActionButton(
                  "Generate Report",
                  Icons.description,
                  Colors.teal,
                  _generateReport,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton(String label, IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 100,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentIncidentsPreview() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              "Recent Active Incidents",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextButton(
              onPressed: () => setState(() => _selectedIndex = 1),
              child: const Row(
                children: [
                  Text("View All"),
                  SizedBox(width: 4),
                  Icon(Icons.arrow_forward, size: 16),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        StreamBuilder<DatabaseEvent>(
          stream: _alertsRef
              .orderByChild('status')
              .equalTo('active')
              .limitToLast(3)
              .onValue,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            
            if (!snapshot.hasData || snapshot.data!.snapshot.value == null) {
              return _buildEmptyState(
                "No active incidents",
                "All incidents are currently resolved",
                Icons.check_circle_outline,
              );
            }

            final alertsMap = Map<String, dynamic>.from(snapshot.data!.snapshot.value as Map);
            final alertsList = alertsMap.entries.map((e) {
              final data = Map<String, dynamic>.from(e.value);
              data['id'] = e.key;
              return data;
            }).toList();

            alertsList.sort((a, b) => (b['timestamp'] ?? 0).compareTo(a['timestamp'] ?? 0));

            return Column(
              children: alertsList.map((alert) => _buildIncidentPreviewItem(alert)).toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _buildIncidentPreviewItem(Map<String, dynamic> alert) {
    // ignore: unused_local_variable
    final status = alert['status']?.toString() ?? 'active';
    final priority = alert['priority']?.toString() ?? 'normal';
    final title = alert['title'] ?? 'Fire Alert';
    final location = alert['location'] ?? 'Location unknown';
    final distance = _calculateDistanceToIncident(alert);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: _getPriorityColor(priority).withOpacity(0.3),
          width: 1,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        leading: Container(
          width: 8,
          decoration: BoxDecoration(
            color: _getPriorityColor(priority),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: _getPriorityColor(priority).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _getPriorityColor(priority).withOpacity(0.3)),
              ),
              child: Text(
                priority.toUpperCase(),
                style: TextStyle(
                  fontSize: 10,
                  color: _getPriorityColor(priority),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.location_on, size: 12, color: Colors.grey),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    location,
                    style: const TextStyle(fontSize: 11),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (distance != null && _currentPosition != null)
              Row(
                children: [
                  Icon(Icons.linear_scale, size: 12, color: Colors.green),
                  const SizedBox(width: 4),
                  Text(
                    distance,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
          ],
        ),
        trailing: IconButton(
          icon: const Icon(Icons.arrow_forward_ios, size: 16),
          onPressed: () => _showIncidentDetails(alert),
        ),
      ),
    );
  }

  String? _calculateDistanceToIncident(Map<String, dynamic> alert) {
    if (_currentPosition == null || alert['latitude'] == null || alert['longitude'] == null) {
      return null;
    }

    try {
      final incidentLat = (alert['latitude'] as num).toDouble();
      final incidentLon = (alert['longitude'] as num).toDouble();
      
      final distance = _calculateDistance(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        incidentLat,
        incidentLon,
      );

      if (distance < 1000) {
        return '${distance.toStringAsFixed(0)} m away';
      } else {
        return '${(distance / 1000).toStringAsFixed(1)} km away';
      }
    } catch (e) {
      return null;
    }
  }

  double _calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    const earthRadius = 6371000.0; // meters
    
    final lat1Rad = lat1 * math.pi / 180;
    final lon1Rad = lon1 * math.pi / 180;
    final lat2Rad = lat2 * math.pi / 180;
    final lon2Rad = lon2 * math.pi / 180;
    
    final dLat = lat2Rad - lat1Rad;
    final dLon = lon2Rad - lon1Rad;
    
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
            math.cos(lat1Rad) * math.cos(lat2Rad) *
            math.sin(dLon / 2) * math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    
    return earthRadius * c;
  }

  // ---------------- ACTIVE INCIDENTS TAB ----------------
  Widget _buildActiveIncidentsTab() {
    return RefreshIndicator(
      onRefresh: () async {
        setState(() {});
        await Future.delayed(const Duration(seconds: 1));
      },
      child: StreamBuilder<DatabaseEvent>(
        stream: _alertsRef
            .orderByChild('status')
            .equalTo('active')
            .onValue,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          
          if (snapshot.hasError) {
            return _buildErrorState("Failed to load incidents", snapshot.error.toString());
          }
          
          if (!snapshot.hasData || snapshot.data!.snapshot.value == null) {
            return _buildEmptyState(
              "No active incidents",
              "All incidents are currently resolved",
              Icons.check_circle_outline,
            );
          }

          final alertsMap = Map<String, dynamic>.from(snapshot.data!.snapshot.value as Map);
          final alertsList = alertsMap.entries.map((e) {
            final data = Map<String, dynamic>.from(e.value);
            data['id'] = e.key;
            return data;
          }).toList();

          alertsList.sort((a, b) => (b['timestamp'] ?? 0).compareTo(a['timestamp'] ?? 0));

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: alertsList.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) => _buildActiveIncidentItem(alertsList[index]),
          );
        },
      ),
    );
  }

  Widget _buildActiveIncidentItem(Map<String, dynamic> alert) {
    final priority = alert['priority']?.toString() ?? 'normal';
    final title = alert['title'] ?? 'Fire Alert';
    final description = alert['description'] ?? '';
    final location = alert['location'] ?? '';
    final time = alert['time'] ?? 'Unknown';
    final distance = _calculateDistanceToIncident(alert);

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _getPriorityColor(priority).withOpacity(0.1),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: _getPriorityColor(priority).withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _getPriorityIcon(priority),
                    color: _getPriorityColor(priority),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: _getPriorityColor(priority).withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _getPriorityColor(priority)),
                            ),
                            child: Text(
                              priority.toUpperCase(),
                              style: TextStyle(
                                fontSize: 10,
                                color: _getPriorityColor(priority),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.access_time, size: 14, color: Colors.grey),
                          const SizedBox(width: 4),
                          Text(time, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (description.isNotEmpty) ...[
                  Text(
                    description,
                    style: const TextStyle(fontSize: 14),
                  ),
                  const SizedBox(height: 12),
                ],
                
                if (location.isNotEmpty) ...[
                  Row(
                    children: [
                      Icon(Icons.location_on, size: 16, color: Colors.redAccent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          location,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                
                if (distance != null && _currentPosition != null) ...[
                  Row(
                    children: [
                      Icon(Icons.linear_scale, size: 16, color: Colors.green),
                      const SizedBox(width: 8),
                      Text(
                        distance,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.green,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.map, size: 16),
                        label: const Text("Navigate"),
                        onPressed: () => _navigateToIncident(alert),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.blueAccent,
                          side: BorderSide(color: Colors.blueAccent.withOpacity(0.3)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.directions_run, size: 16),
                        label: const Text("Respond"),
                        onPressed: () => _respondToIncident(alert),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          foregroundColor: Colors.white,
                        ),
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
  }

  // ---------------- ASSIGNED REPORTS TAB ----------------
  Widget _buildAssignedReportsTab() {
    return RefreshIndicator(
      onRefresh: () async {
        setState(() {});
        await Future.delayed(const Duration(seconds: 1));
      },
      child: StreamBuilder<DatabaseEvent>(
        stream: _reportsRef
            .orderByChild('responderId')
            .equalTo(_currentUser.uid)
            .onValue,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          
          if (snapshot.hasError) {
            return _buildErrorState("Failed to load reports", snapshot.error.toString());
          }
          
          if (!snapshot.hasData || snapshot.data!.snapshot.value == null) {
            return _buildEmptyState(
              "No assigned reports",
              "When reports are assigned to you, they'll appear here",
              Icons.assignment_outlined,
            );
          }

          final reportsMap = Map<String, dynamic>.from(snapshot.data!.snapshot.value as Map);
          final reportsList = reportsMap.entries.map((e) {
            final data = Map<String, dynamic>.from(e.value);
            data['id'] = e.key;
            return data;
          }).toList();

          reportsList.sort((a, b) => (b['timestamp'] ?? 0).compareTo(a['timestamp'] ?? 0));

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: reportsList.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) => _buildReportItem(reportsList[index]),
          );
        },
      ),
    );
  }

  Widget _buildReportItem(Map<String, dynamic> report) {
    final status = report['status']?.toString() ?? 'pending';
    final title = report['title'] ?? 'Report';
    final description = report['description'] ?? '';
    final timestamp = report['timestamp'] ?? 0;
    final formattedTime = timestamp != 0 
        ? DateFormat('MMM d, HH:mm').format(DateTime.fromMillisecondsSinceEpoch(timestamp))
        : 'Unknown';

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: ExpansionTile(
        leading: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: _getStatusColor(status).withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            _getReportIcon(status),
            color: _getStatusColor(status),
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _getStatusColor(status).withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _getStatusColor(status).withOpacity(0.3)),
              ),
              child: Text(
                status.replaceAll('-', ' ').toUpperCase(),
                style: TextStyle(
                  fontSize: 10,
                  color: _getStatusColor(status),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.access_time, size: 14, color: Colors.grey),
                const SizedBox(width: 4),
                Text(formattedTime, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
          ],
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (description.isNotEmpty) ...[
                  Text(
                    description,
                    style: const TextStyle(fontSize: 14),
                  ),
                  const SizedBox(height: 12),
                ],
                _buildReportActions(report['id'], status),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportActions(String reportId, String currentStatus) {
    return Row(
      children: [
        if (currentStatus != 'in-progress')
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.play_arrow, size: 16),
              label: const Text("Start"),
              onPressed: () => _updateReportStatus(reportId, 'in-progress'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.blue,
              ),
            ),
          ),
        if (currentStatus != 'in-progress') const SizedBox(width: 8),
        if (currentStatus != 'resolved')
          Expanded(
            child: ElevatedButton.icon(
              icon: const Icon(Icons.check_circle, size: 16),
              label: const Text("Complete"),
              onPressed: () => _updateReportStatus(reportId, 'resolved'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
              ),
            ),
          ),
      ],
    );
  }

  // ---------------- PROFILE TAB ----------------
  Widget _buildProfileTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Profile Card
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Stack(
                    children: [
                      Container(
                        width: 100,
                        height: 100,
                        decoration: BoxDecoration(
                          color: Colors.redAccent,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Center(
                          child: Text(
                            _userName.substring(0, 2).toUpperCase(),
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      if (_isLiveTracking)
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.green,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(Icons.location_on, size: 16, color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    _userName,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _userEmail,
                    style: const TextStyle(
                      fontSize: 16,
                      color: Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Chip(
                    label: Text(
                      _vehicleType.replaceAll('_', ' ').toUpperCase(),
                      style: const TextStyle(color: Colors.white),
                    ),
                    backgroundColor: Colors.redAccent,
                  ),
                  const SizedBox(height: 20),
                  _buildProfileInfoRow(Icons.phone, "Phone", _userPhone),
                  _buildProfileInfoRow(Icons.badge, "Responder ID", _currentUser.uid.substring(0, 8) + '...'),
                  _buildProfileInfoRow(Icons.calendar_today, "Member Since", 
                      DateFormat('MMM yyyy').format(_currentUser.metadata.creationTime ?? DateTime.now())),
                  if (_currentPosition != null)
                    _buildProfileInfoRow(Icons.location_on, "Current Location", 
                        "${_currentPosition!.latitude.toStringAsFixed(4)}, ${_currentPosition!.longitude.toStringAsFixed(4)}"),
                ],
              ),
            ),
          ),
          
          const SizedBox(height: 24),
          
          // Settings Section
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  _buildSettingsTile(
                    "Edit Profile",
                    Icons.edit,
                    _editProfile,
                  ),
                  const Divider(height: 1),
                  _buildSettingsTile(
                    "Change Password",
                    Icons.lock,
                    _changePassword,
                  ),
                  const Divider(height: 1),
                  SwitchListTile(
                    title: const Text("Push Notifications"),
                    subtitle: const Text("Receive alerts and updates"),
                    secondary: const Icon(Icons.notifications),
                    value: notificationsEnabled,
                    onChanged: (val) => setState(() => notificationsEnabled = val),
                  ),
                  const Divider(height: 1),
                  _buildSettingsTile(
                    "Tracking History",
                    Icons.history,
                    () => _showTrackingHistory(),
                  ),
                  const Divider(height: 1),
                  _buildSettingsTile(
                    "Help & Support",
                    Icons.help,
                    () => _showHelpSupport(),
                  ),
                  const Divider(height: 1),
                  _buildSettingsTile(
                    "Privacy Policy",
                    Icons.privacy_tip,
                    () => _showPrivacyPolicy(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: Colors.grey, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsTile(String title, IconData icon, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon, color: Colors.redAccent),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  Widget _buildLiveTrackingFAB() {
    return FloatingActionButton(
      onPressed: () {
        if (_isLiveTracking) {
          _stopLiveTracking();
        } else {
          _startLiveTracking();
        }
      },
      backgroundColor: _isLiveTracking ? Colors.green : Colors.redAccent,
      child: Icon(
        _isLiveTracking ? Icons.location_on : Icons.location_off,
        color: Colors.white,
      ),
    );
  }

  // ---------------- HELPER METHODS ----------------
  Widget _buildEmptyState(String title, String subtitle, IconData icon) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 80, color: Colors.grey[400]),
            const SizedBox(height: 20),
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(String title, String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 80, color: Colors.red),
            const SizedBox(height: 20),
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.red,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => setState(() {}),
              child: const Text("Retry"),
            ),
          ],
        ),
      ),
    );
  }

  Color _getPriorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'high': return Colors.red;
      case 'medium': return Colors.orange;
      case 'low': return Colors.green;
      default: return Colors.grey;
    }
  }

  IconData _getPriorityIcon(String priority) {
    switch (priority.toLowerCase()) {
      case 'high': return Icons.priority_high;
      case 'medium': return Icons.arrow_upward;
      case 'low': return Icons.arrow_downward;
      default: return Icons.flag;
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'active':
      case 'pending':
        return Colors.red;
      case 'in-progress':
      case 'responding':
        return Colors.orange;
      case 'resolved':
      case 'completed':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  IconData _getReportIcon(String status) {
    switch (status.toLowerCase()) {
      case 'pending': return Icons.pending;
      case 'in-progress': return Icons.play_arrow;
      case 'resolved': return Icons.check_circle;
      default: return Icons.assignment;
    }
  }

  BottomNavigationBar _buildBottomNavBar() {
    return BottomNavigationBar(
      currentIndex: _selectedIndex,
      selectedItemColor: Colors.redAccent,
      unselectedItemColor: Colors.grey,
      selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
      type: BottomNavigationBarType.fixed,
      onTap: (index) => setState(() => _selectedIndex = index),
      items: const [
        BottomNavigationBarItem(
          icon: Icon(Icons.dashboard_outlined),
          activeIcon: Icon(Icons.dashboard),
          label: "Dashboard",
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.warning_outlined),
          activeIcon: Icon(Icons.warning),
          label: "Incidents",
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.assignment_outlined),
          activeIcon: Icon(Icons.assignment),
          label: "Reports",
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.person_outlined),
          activeIcon: Icon(Icons.person),
          label: "Profile",
        ),
      ],
    );
  }

  // ---------------- ACTION METHODS ----------------
  void _showIncidentDetails(Map<String, dynamic> alert) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(alert['title'] ?? 'Incident Details'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (alert['description'] != null) ...[
                Text(alert['description']!),
                const SizedBox(height: 16),
              ],
              _buildDetailRow("Status", alert['status'] ?? 'active'),
              _buildDetailRow("Priority", alert['priority'] ?? 'normal'),
              _buildDetailRow("Time", alert['time'] ?? 'Unknown'),
              if (alert['location'] != null) _buildDetailRow("Location", alert['location']!),
              if (alert['reporter'] != null) _buildDetailRow("Reporter", alert['reporter']!),
              if (alert['latitude'] != null && alert['longitude'] != null)
                _buildDetailRow("Coordinates", "${alert['latitude']}, ${alert['longitude']}"),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
          ElevatedButton(
            onPressed: () => _respondToIncident(alert),
            child: const Text("Respond Now"),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              "$label:",
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  void _respondToIncident(Map<String, dynamic> alert) async {
    try {
      // Update incident with responder info
      await _alertsRef.child(alert['id']).update({
        'responderId': _currentUser.uid,
        'responderName': _userName,
        'status': 'responding',
        'responseTime': DateTime.now().millisecondsSinceEpoch,
      });

      // Update responder status
      await _updateResponderStatus('responding');

      // Create report assignment
      await _reportsRef.push().set({
        'alertId': alert['id'],
        'responderId': _currentUser.uid,
        'title': alert['title'] ?? 'Incident Response',
        'description': alert['description'] ?? '',
        'status': 'in-progress',
        'location': alert['location'],
        'latitude': alert['latitude'],
        'longitude': alert['longitude'],
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text("You are now responding to this incident"),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );

      Navigator.pop(context); // Close dialog
      setState(() => _selectedIndex = 2); // Go to reports tab
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Error: ${e.toString()}"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _updateReportStatus(String reportId, String status) async {
    try {
      await _reportsRef.child(reportId).update({
        'status': status,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      });

      if (status == 'resolved') {
        await _updateResponderStatus('available');
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Report status updated to $status"),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Error: ${e.toString()}"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _navigateToIncident(Map<String, dynamic> alert) async {
    if (alert['latitude'] == null || alert['longitude'] == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("No coordinates available for navigation"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }
    
    try {
      final lat = alert['latitude'] as num;
      final lon = alert['longitude'] as num;
      final url = Uri.parse("https://www.google.com/maps/dir/?api=1&destination=$lat,$lon&travelmode=driving");
      
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        throw 'Could not launch URL';
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Could not open navigation app"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _navigateToLiveMap() {
    // This should navigate to your TrackPage with responder tracking
    Navigator.pushNamed(context, '/live-tracking');
  }

  void _showStatusUpdateDialog() {
    final statuses = ['available', 'busy', 'responding', 'on_break', 'off_duty'];
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Update Status"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: statuses.map((status) {
            return ListTile(
              leading: Icon(
                _getStatusIconForDialog(status),
                color: _getStatusColor(status),
              ),
              title: Text(
                status.replaceAll('_', ' ').toUpperCase(),
                style: TextStyle(
                  color: _getStatusColor(status),
                  fontWeight: FontWeight.w500,
                ),
              ),
              onTap: () async {
                await _updateResponderStatus(status);
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text("Status updated to ${status.replaceAll('_', ' ')}"),
                    backgroundColor: Colors.green,
                  ),
                );
              },
            );
          }).toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
        ],
      ),
    );
  }

  IconData _getStatusIconForDialog(String status) {
    switch (status) {
      case 'available': return Icons.check_circle;
      case 'busy': return Icons.work;
      case 'responding': return Icons.directions_run;
      case 'on_break': return Icons.free_breakfast;
      case 'off_duty': return Icons.home;
      default: return Icons.info;
    }
  }

  void _showMyLocation() {
    if (_currentPosition == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Location not available"),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("My Location"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.location_on, size: 48, color: Colors.redAccent),
            const SizedBox(height: 16),
            Text(
              "${_currentPosition!.latitude.toStringAsFixed(6)}, ${_currentPosition!.longitude.toStringAsFixed(6)}",
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              "Accuracy: ${_currentPosition!.accuracy.toStringAsFixed(0)}m",
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
          ElevatedButton(
            onPressed: () async {
              final url = Uri.parse("https://www.google.com/maps/search/?api=1&query=${_currentPosition!.latitude},${_currentPosition!.longitude}");
              if (await canLaunchUrl(url)) {
                await launchUrl(url);
              }
            },
            child: const Text("View on Map"),
          ),
        ],
      ),
    );
  }

  void _generateReport() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Generate Report"),
        content: const Text("This feature is coming soon"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  void _editProfile() {
    final nameController = TextEditingController(text: _userName);
    final phoneController = TextEditingController(text: _userPhone);
    final vehicleController = TextEditingController(text: _vehicleType);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Profile'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  prefixIcon: Icon(Icons.person),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phoneController,
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  prefixIcon: Icon(Icons.phone),
                ),
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: vehicleController.text,
                decoration: const InputDecoration(
                  labelText: 'Vehicle Type',
                  prefixIcon: Icon(Icons.directions_car),
                ),
                items: ['fire_truck', 'ambulance', 'police_car', 'other']
                    .map((vehicle) => DropdownMenuItem(
                          value: vehicle,
                          child: Text(vehicle.replaceAll('_', ' ').toUpperCase()),
                        ))
                    .toList(),
                onChanged: (value) => vehicleController.text = value!,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await _usersRef.child(_currentUser.uid).update({
                  'name': nameController.text.trim(),
                  'phone': phoneController.text.trim(),
                  'vehicleType': vehicleController.text.trim(),
                  'updatedAt': DateTime.now().millisecondsSinceEpoch,
                });

                await _respondersRef.child(_currentUser.uid).update({
                  'name': nameController.text.trim(),
                  'phone': phoneController.text.trim(),
                  'vehicleType': vehicleController.text.trim(),
                });
                
                await _loadUserProfile();
                
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Profile updated successfully'),
                    backgroundColor: Colors.green,
                  ),
                );
                Navigator.pop(context);
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Error: ${e.toString()}'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _changePassword() {
    final currentPasswordController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change Password'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: currentPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Current Password',
                  prefixIcon: Icon(Icons.lock),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: newPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New Password',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmPasswordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm New Password',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (newPasswordController.text != confirmPasswordController.text) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text("New passwords don't match"),
                    backgroundColor: Colors.red,
                  ),
                );
                return;
              }

              try {
                final cred = EmailAuthProvider.credential(
                  email: _currentUser.email!,
                  password: currentPasswordController.text.trim(),
                );
                await _currentUser.reauthenticateWithCredential(cred);
                await _currentUser.updatePassword(newPasswordController.text.trim());

                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Password changed successfully'),
                    backgroundColor: Colors.green,
                  ),
                );
                Navigator.pop(context);
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Error: ${e.toString()}'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            child: const Text('Change'),
          ),
        ],
      ),
    );
  }

  void _logout() async {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              await _stopLiveTracking();
              await FirebaseAuth.instance.signOut();
              Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }

  void _callEmergency() async {
    final Uri url = Uri(scheme: 'tel', path: '112');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Could not make emergency call"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showTrackingHistory() {
    // Implement tracking history view
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Tracking history feature coming soon"),
        backgroundColor: Colors.blue,
      ),
    );
  }

  void _showHelpSupport() {
    // Implement help and support
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Help & support feature coming soon"),
        backgroundColor: Colors.blue,
      ),
    );
  }

  void _showPrivacyPolicy() {
    // Implement privacy policy
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Privacy policy feature coming soon"),
        backgroundColor: Colors.blue,
      ),
    );
  }

  void _showNotifications() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Notifications feature coming soon"),
        backgroundColor: Colors.blue,
      ),
    );
  }
}