// ignore_for_file: deprecated_member_use, duplicate_ignore

import 'dart:async'; // Add this import for TimeoutException
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:fire_response_app/modules/admin/manage_users_page.dart';
import 'package:fire_response_app/modules/admin/view_reports_page.dart';
import 'package:fire_response_app/modules/admin/safety_tips_page.dart';
import 'package:fire_response_app/modules/auth/login_page.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final Map<String, int> _notifications = {
    "orders": 0,
    "reports": 0,
    "users": 0,
  };

  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref();
  bool _isLoading = true;
  bool _hasError = false;
  String _errorMessage = '';
  
  // Firebase listeners
  StreamSubscription<DatabaseEvent>? _ordersSubscription;
  StreamSubscription<DatabaseEvent>? _reportsSubscription;
  StreamSubscription<DatabaseEvent>? _usersSubscription;

  @override
  void initState() {
    super.initState();
    // Initialize with a small delay to let Firebase initialize
    Future.delayed(const Duration(milliseconds: 500), () {
      _initializeData();
    });
  }

  Future<void> _initializeData() async {
    if (!mounted) return;
    
    try {
      // First, check Firebase connection
      await _dbRef.child('.info/connected').once().timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw TimeoutException('Firebase connection timeout'),
      );

      // Load initial data
      await _loadInitialCounts();
      
      // Then set up real-time listeners
      _setupListeners();

      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = false;
        });
      }
    } catch (e) {
      debugPrint('❌ Firebase initialization error: $e');
      
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
          _errorMessage = 'Failed to connect to database: ${e.toString().split(':').last}';
        });
        
        // Show error snackbar
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Connection error: ${e.toString().split(':').last}'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 3),
            ),
          );
        });
      }
    }
  }

  Future<void> _loadInitialCounts() async {
    try {
      debugPrint('📊 Loading initial counts...');
      
      // Load orders count (if still needed for other purposes)
      final ordersSnapshot = await _dbRef.child('orders').once();
      _notifications['orders'] = _countPendingOrders(ordersSnapshot.snapshot);
      
      // Load reports count
      final reportsSnapshot = await _dbRef.child('reports').once();
      _notifications['reports'] = _countUnresolvedReports(reportsSnapshot.snapshot);
      
      // Load users count
      final usersSnapshot = await _dbRef.child('users').once();
      _notifications['users'] = usersSnapshot.snapshot.exists 
          ? (usersSnapshot.snapshot.value as Map<dynamic, dynamic>).length 
          : 0;

      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      debugPrint('❌ Error loading initial counts: $e');
    }
  }

  void _setupListeners() {
    try {
      // Cancel existing subscriptions if any
      _ordersSubscription?.cancel();
      _reportsSubscription?.cancel();
      _usersSubscription?.cancel();

      // Orders listener (if still needed for notifications)
      _ordersSubscription = _dbRef.child('orders').onValue.listen((event) {
        if (!mounted) return;
        final count = _countPendingOrders(event.snapshot);
        _updateNotificationCount('orders', count);
      }, onError: (error) {
        debugPrint('❌ Orders listener error: $error');
      });

      // Reports listener
      _reportsSubscription = _dbRef.child('reports').onValue.listen((event) {
        if (!mounted) return;
        final count = _countUnresolvedReports(event.snapshot);
        _updateNotificationCount('reports', count);
      }, onError: (error) {
        debugPrint('❌ Reports listener error: $error');
      });

      // Users listener
      _usersSubscription = _dbRef.child('users').onValue.listen((event) {
        if (!mounted) return;
        final count = event.snapshot.exists 
            ? (event.snapshot.value as Map<dynamic, dynamic>).length 
            : 0;
        _updateNotificationCount('users', count);
      }, onError: (error) {
        debugPrint('❌ Users listener error: $error');
      });

      debugPrint('✅ Listeners setup complete');
    } catch (e) {
      debugPrint('❌ Error setting up listeners: $e');
    }
  }

  int _countPendingOrders(DataSnapshot snapshot) {
    try {
      if (!snapshot.exists) return 0;
      
      final data = snapshot.value;
      if (data == null || data is! Map) return 0;
      
      int pendingCount = 0;
      // ignore: unnecessary_cast
      final orders = data as Map<dynamic, dynamic>;
      
      orders.forEach((key, value) {
        if (value is Map) {
          final status = (value['status'] as String?)?.toLowerCase() ?? '';
          if (status == 'pending') {
            pendingCount++;
          }
        }
      });
      
      return pendingCount;
    } catch (e) {
      debugPrint('❌ Error counting pending orders: $e');
      return 0;
    }
  }

  int _countUnresolvedReports(DataSnapshot snapshot) {
    try {
      if (!snapshot.exists) return 0;
      
      final data = snapshot.value;
      if (data == null || data is! Map) return 0;
      
      int unresolvedCount = 0;
      // ignore: unnecessary_cast
      final reports = data as Map<dynamic, dynamic>;
      
      reports.forEach((key, value) {
        if (value is Map) {
          final status = (value['status'] as String?)?.toLowerCase() ?? '';
          // Consider reports as unresolved if they're not 'resolved' or 'closed'
          if (status != 'resolved' && status != 'closed' && status != 'completed') {
            unresolvedCount++;
          }
        }
      });
      
      return unresolvedCount;
    } catch (e) {
      debugPrint('❌ Error counting unresolved reports: $e');
      return 0;
    }
  }

  void _updateNotificationCount(String key, int count) {
    if (!mounted) return;
    
    if (_notifications[key] != count) {
      setState(() {
        _notifications[key] = count;
      });
    }
  }

  @override
  void dispose() {
    // Clean up all listeners
    _ordersSubscription?.cancel();
    _reportsSubscription?.cancel();
    _usersSubscription?.cancel();
    
    super.dispose();
  }

  Future<void> _logout() async {
    try {
      // Show confirmation dialog
      final shouldLogout = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Confirm Logout'),
          content: const Text('Are you sure you want to logout?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Logout', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );

      if (shouldLogout == true) {
        await FirebaseAuth.instance.signOut();
        
        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const LoginPage()),
            (route) => false,
          );
        }
      }
    } catch (e) {
      debugPrint('❌ Logout error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Logout failed: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _navigate(Widget page) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
  }

  Future<void> _refreshData() async {
    if (!mounted) return;
    
    setState(() {
      _isLoading = true;
      _hasError = false;
    });

    await _loadInitialCounts();
    
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _debugCheckCounts() async {
    try {
      debugPrint('🔍 Checking all counts...');
      
      final ordersCount = _countPendingOrders(
        (await _dbRef.child('orders').once()).snapshot
      );
      final reportsCount = _countUnresolvedReports(
        (await _dbRef.child('reports').once()).snapshot
      );
      final usersSnapshot = await _dbRef.child('users').once();
      final usersCount = usersSnapshot.snapshot.exists 
          ? (usersSnapshot.snapshot.value as Map<dynamic, dynamic>).length 
          : 0;
      
      // Update UI
      _updateNotificationCount('orders', ordersCount);
      _updateNotificationCount('reports', reportsCount);
      _updateNotificationCount('users', usersCount);
      
      // Show snackbar
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Refreshed: $reportsCount reports, $usersCount users'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      debugPrint('❌ Debug check error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Refresh failed: ${e.toString().split(':').last}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 600;

    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.redAccent,
        title: const Text(
          "Admin Dashboard",
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: "Refresh",
            onPressed: _refreshData,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: "Logout",
            onPressed: _logout,
          ),
        ],
      ),
      body: _buildBody(context, isMobile, user),
      floatingActionButton: FloatingActionButton(
        onPressed: _debugCheckCounts,
        backgroundColor: Colors.redAccent,
        child: const Icon(Icons.refresh, color: Colors.white),
        tooltip: "Refresh Counts",
      ),
    );
  }

  Widget _buildBody(BuildContext context, bool isMobile, User? user) {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Colors.redAccent),
            SizedBox(height: 16),
            Text(
              "Loading dashboard...",
              style: TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    if (_hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 60,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 20),
              Text(
                "Connection Error",
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _errorMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _refreshData,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 12),
                ),
                child: const Text(
                  "Retry",
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        RefreshIndicator(
          color: Colors.redAccent,
          onRefresh: _refreshData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              children: [
                // Top Header
                _buildHeader(user, isMobile),
                
                // Stats Cards
                _buildStatsCards(isMobile),
                
                // Admin Features Grid
                _buildFeaturesGrid(isMobile),
                
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
        
        // Loading overlay
        if (_isLoading)
          Container(
            color: Colors.black.withOpacity(0.3),
            child: const Center(
              child: CircularProgressIndicator(color: Colors.redAccent),
            ),
          ),
      ],
    );
  }

  Widget _buildHeader(User? user, bool isMobile) {
    return Container(
      margin: EdgeInsets.symmetric(
        horizontal: isMobile ? 16 : 24,
        vertical: 16,
      ),
      padding: EdgeInsets.all(isMobile ? 16 : 20),
      decoration: BoxDecoration(
        color: Colors.redAccent.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.redAccent.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: isMobile ? 60 : 70,
            height: isMobile ? 60 : 70,
            decoration: BoxDecoration(
              color: Colors.redAccent,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.admin_panel_settings,
              color: Colors.white,
              size: 30,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Welcome, Admin 👋",
                  style: TextStyle(
                    fontSize: isMobile ? 18 : 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  user?.email ?? 'Unknown',
                  style: TextStyle(
                    fontSize: isMobile ? 14 : 15,
                    color: Colors.black54,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _buildCountBadge(
                      'Users',
                      _notifications['users'] ?? 0,
                      Colors.indigo,
                    ),
                    _buildCountBadge(
                      'Reports',
                      _notifications['reports'] ?? 0,
                      Colors.purpleAccent,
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

  Widget _buildCountBadge(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsCards(bool isMobile) {
    return Container(
      height: isMobile ? 100 : 120,
      margin: EdgeInsets.symmetric(
        horizontal: isMobile ? 16 : 24,
        vertical: 8,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildStatCard(
            title: "Users",
            count: _notifications['users'] ?? 0,
            color: Colors.indigo,
            icon: Icons.group,
            isMobile: isMobile,
          ),
          _buildStatCard(
            title: "Reports",
            count: _notifications['reports'] ?? 0,
            color: Colors.purpleAccent,
            icon: Icons.report_problem,
            isMobile: isMobile,
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required int count,
    required Color color,
    required IconData icon,
    required bool isMobile,
  }) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8), // Increased margin for fewer cards
        padding: EdgeInsets.all(isMobile ? 12 : 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              _withOpacity(color, 0.9),
              _withOpacity(color, 0.7),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            BoxShadow(
              color: _withOpacity(color, 0.3),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: Colors.white, size: isMobile ? 18 : 20),
                const SizedBox(width: 8),
                Text(
                  '$count',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: isMobile ? 20 : 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: TextStyle(
                color: Colors.white.withOpacity(0.9),
                fontSize: isMobile ? 12 : 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeaturesGrid(bool isMobile) {
    final crossAxisCount = isMobile ? 2 : 3;
    final childAspectRatio = isMobile ? 1.2 : 1.3;

    return Padding(
      padding: EdgeInsets.all(isMobile ? 16 : 24),
      child: GridView.count(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 15,
        mainAxisSpacing: 15,
        childAspectRatio: childAspectRatio,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          _buildFeatureCard(
            icon: Icons.report_problem_outlined,
            title: "View Reports",
            color: Colors.purpleAccent,
            notificationCount: _notifications["reports"] ?? 0,
            onTap: () => _navigate(const ViewReportPage()),
          ),
          _buildFeatureCard(
            icon: Icons.group,
            title: "Manage Users",
            color: Colors.indigo,
            notificationCount: _notifications["users"] ?? 0,
            onTap: () => _navigate(const ManageUserPage()),
          ),
          _buildFeatureCard(
            icon: Icons.lightbulb_outlined,
            title: "Safety Tips",
            color: Colors.orangeAccent,
            notificationCount: 0,
            onTap: () => _navigate(const SafetyTipsPage()),
          ),
          _buildFeatureCard(
            icon: Icons.settings,
            title: "Settings",
            color: Colors.blueGrey,
            notificationCount: 0,
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text("Settings page coming soon!"),
                  backgroundColor: Colors.blueGrey,
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureCard({
    required IconData icon,
    required String title,
    required Color color,
    required int notificationCount,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Card(
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
        ),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            gradient: LinearGradient(
              colors: [
                _withOpacity(color, 0.1),
                _withOpacity(color, 0.05),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Stack(
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _withOpacity(color, 0.1),
                          shape: BoxShape.circle,
                          border: Border.all(color: _withOpacity(color, 0.3)),
                        ),
                        child: Icon(
                          icon,
                          size: 28,
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                      ),
                    ],
                  ),
                ),
              ),
              if (notificationCount > 0)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: _withOpacity(Colors.redAccent, 0.5),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Text(
                      notificationCount > 99 ? '99+' : '$notificationCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // Helper method to replace deprecated withOpacity
  Color _withOpacity(Color color, double opacity) {
    return color.withOpacity(opacity);
  }
}