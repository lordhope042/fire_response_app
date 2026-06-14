import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';

class ReportHistoryPage extends StatefulWidget {
  const ReportHistoryPage({super.key});

  @override
  State<ReportHistoryPage> createState() => _ReportHistoryPageState();
}

class _ReportHistoryPageState extends State<ReportHistoryPage> {
  final DatabaseReference _reportsRef = FirebaseDatabase.instance.ref("reports");
  final User? _currentUser = FirebaseAuth.instance.currentUser;
  
  // UI State
  bool _isLoading = true;
  String _selectedFilter = "All";
  List<String> _filterOptions = ["All", "Pending", "Processing", "Resolved", "Cancelled"];
  List<Map<String, dynamic>> _reports = [];
  List<Map<String, dynamic>> _filteredReports = [];
  
  // Stats
  int _totalReports = 0;
  int _pendingReports = 0;
  int _resolvedReports = 0;
  
  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports() async {
    try {
      if (_currentUser == null) {
        setState(() => _isLoading = false);
        return;
      }

      final snapshot = await _reportsRef
          .orderByChild("timestamp")
          .once();

      if (snapshot.snapshot.exists) {
        final Map<dynamic, dynamic> data = snapshot.snapshot.value as Map<dynamic, dynamic>;
        _reports = [];
        
        data.forEach((key, value) {
          if (value != null && value is Map<dynamic, dynamic>) {
            final report = Map<String, dynamic>.from(value);
            
            // Only show reports for current user
            if (report["userId"] == _currentUser.uid) {
              // Handle image URLs properly
              List<String> imageUrls = [];
              if (report["imageUrls"] != null) {
                if (report["imageUrls"] is List) {
                  for (var url in report["imageUrls"] as List) {
                    if (url != null && url.toString().isNotEmpty) {
                      imageUrls.add(url.toString());
                    }
                  }
                }
              }
              
              // Handle placeholder images if no URLs
              if (imageUrls.isEmpty && report.containsKey("imageCount") && (report["imageCount"] ?? 0) > 0) {
                int imageCount = report["imageCount"] is int ? report["imageCount"] : 1;
                for (int i = 0; i < imageCount; i++) {
                  imageUrls.add("https://picsum.photos/400/300?random=${DateTime.now().millisecondsSinceEpoch}-$i");
                }
              }
              
              _reports.add({
                "reportId": key.toString(),
                "description": report["description"]?.toString() ?? "No description",
                "fireType": report["fireType"]?.toString() ?? "Unknown",
                "severity": (report["severity"] ?? 1).toDouble(),
                "status": report["status"]?.toString() ?? "Pending",
                "timestamp": report["timestamp"] ?? "",
                "latitude": (report["latitude"] ?? 0.0).toDouble(),
                "longitude": (report["longitude"] ?? 0.0).toDouble(),
                "address": report["address"]?.toString() ?? "Location unknown",
                "imageUrls": imageUrls,
                "imageCount": imageUrls.length,
                "accuracy": (report["accuracy"] ?? 0.0).toDouble(),
                "name": report["name"]?.toString() ?? "Anonymous",
                "phone": report["phone"]?.toString() ?? "N/A",
                "email": report["email"]?.toString() ?? "",
                "device": report["device"]?.toString() ?? "Unknown",
              });
            }
          }
        });

        // Sort by timestamp (newest first)
        _reports.sort((a, b) {
          final aTime = _parseDateTime(a["timestamp"] as String);
          final bTime = _parseDateTime(b["timestamp"] as String);
          return bTime.compareTo(aTime);
        });
        
        // Calculate stats
        _calculateStats();
        
        setState(() {
          _isLoading = false;
          _filteredReports = _getFilteredReports();
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      debugPrint("Error loading reports: $e");
      setState(() => _isLoading = false);
    }
  }

  void _calculateStats() {
    _totalReports = _reports.length;
    _pendingReports = _reports.where((report) => report["status"] == "Pending").length;
    _resolvedReports = _reports.where((report) => report["status"] == "Resolved").length;
  }

  List<Map<String, dynamic>> _getFilteredReports() {
    if (_selectedFilter == "All") return _reports;
    return _reports.where((report) => report["status"] == _selectedFilter).toList();
  }

  DateTime _parseDateTime(String timestamp) {
    try {
      return DateTime.parse(timestamp);
    } catch (e) {
      return DateTime.now();
    }
  }

  String _formatDateTime(String timestamp) {
    try {
      final date = DateTime.parse(timestamp);
      return DateFormat('dd MMM yyyy, hh:mm a').format(date);
    } catch (e) {
      return "Unknown date";
    }
  }

  String _formatTimeAgo(String timestamp) {
    try {
      final date = DateTime.parse(timestamp);
      final now = DateTime.now();
      final difference = now.difference(date);
      
      if (difference.inMinutes < 1) return "Just now";
      if (difference.inHours < 1) return "${difference.inMinutes}m ago";
      if (difference.inDays < 1) return "${difference.inHours}h ago";
      if (difference.inDays < 7) return "${difference.inDays}d ago";
      if (difference.inDays < 30) return "${(difference.inDays / 7).floor()}w ago";
      if (difference.inDays < 365) return "${(difference.inDays / 30).floor()}mo ago";
      return "${(difference.inDays / 365).floor()}y ago";
    } catch (e) {
      return "";
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case "Pending":
        return Colors.orange;
      case "Processing":
        return Colors.blue;
      case "Resolved":
        return Colors.green;
      case "Cancelled":
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case "Pending":
        return Icons.pending;
      case "Processing":
        return Icons.autorenew;
      case "Resolved":
        return Icons.check_circle;
      case "Cancelled":
        return Icons.cancel;
      default:
        return Icons.report;
    }
  }

  Color _getSeverityColor(double severity) {
    if (severity >= 4) return Colors.red;
    if (severity >= 3) return Colors.orange;
    if (severity >= 2) return const Color.fromRGBO(255, 193, 7, 1);
    return Colors.green;
  }

  Future<void> _openLocationOnMap(double lat, double lng) async {
    final url = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng'
    );

    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        _showSnackBar("Could not open maps", Colors.orange);
      }
    } catch (e) {
      debugPrint("❌ Error launching URL: $e");
      _showSnackBar("Could not open maps", Colors.orange);
    }
  }

  void _showReportDetails(Map<String, dynamic> report) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: _buildReportDetailsModal(report),
      ),
    );
  }

  void _showSnackBar(String message, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Widget _buildStatsSummary() {
    return Card(
      elevation: 3,
      margin: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildStatCard("Total", _totalReports.toString(), Colors.blue),
                _buildStatCard("Pending", _pendingReports.toString(), Colors.orange),
                _buildStatCard("Resolved", _resolvedReports.toString(), Colors.green),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              "Your fire report history",
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[600],
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCard(String label, String value, Color color) {
    return Column(
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: Color.fromRGBO(color.red, color.green, color.blue, 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[600],
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChips() {
    return Container(
      height: 50,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _filterOptions.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = _filterOptions[index];
          return ChoiceChip(
            label: Text(filter),
            selected: _selectedFilter == filter,
            selectedColor: _getStatusColor(filter == "All" ? "Pending" : filter),
            labelStyle: TextStyle(
              color: _selectedFilter == filter ? Colors.white : Colors.black,
              fontWeight: FontWeight.w500,
            ),
            onSelected: (selected) {
              setState(() {
                _selectedFilter = filter;
                _filteredReports = _getFilteredReports();
              });
            },
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.history,
            size: 80,
            color: Colors.grey[300],
          ),
          const SizedBox(height: 20),
          Text(
            "No reports yet",
            style: TextStyle(
              fontSize: 20,
              color: Colors.grey[600],
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            "Your fire reports will appear here",
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[500],
            ),
          ),
          const SizedBox(height: 30),
          ElevatedButton.icon(
            onPressed: _loadReports,
            icon: const Icon(Icons.refresh),
            label: const Text("Refresh"),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blueAccent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportsList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _filteredReports.length,
      itemBuilder: (context, index) {
        final report = _filteredReports[index];
        return _buildReportCard(report, index);
      },
    );
  }

  Widget _buildReportCard(Map<String, dynamic> report, int index) {
    final hasImages = (report["imageCount"] as int) > 0;
    final timeAgo = _formatTimeAgo(report["timestamp"] as String);
    final imageUrls = (report["imageUrls"] as List).cast<String>();
    
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: () => _showReportDetails(report),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row
              Row(
                children: [
                  // Status badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Color.fromRGBO(
                        _getStatusColor(report["status"] as String).red,
                        _getStatusColor(report["status"] as String).green,
                        _getStatusColor(report["status"] as String).blue,
                        0.1,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _getStatusColor(report["status"] as String),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _getStatusIcon(report["status"] as String),
                          size: 14,
                          color: _getStatusColor(report["status"] as String),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          report["status"] as String,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _getStatusColor(report["status"] as String),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  // Severity indicator
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Color.fromRGBO(
                        _getSeverityColor(report["severity"] as double).red,
                        _getSeverityColor(report["severity"] as double).green,
                        _getSeverityColor(report["severity"] as double).blue,
                        0.1,
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.local_fire_department,
                          size: 14,
                          color: _getSeverityColor(report["severity"] as double),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          "Severity: ${(report["severity"] as double).toInt()}/5",
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _getSeverityColor(report["severity"] as double),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 12),
              
              // Report content
              Text(
                report["description"] as String,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              
              const SizedBox(height: 12),
              
              // Images preview (if available)
              if (hasImages) _buildImagePreview(imageUrls),
              
              // Details row
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  // Fire type
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.fireplace,
                        size: 14,
                        color: Colors.grey[600],
                      ),
                      const SizedBox(width: 4),
                      Text(
                        report["fireType"] as String,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                  
                  // Images count
                  if (hasImages)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.photo,
                          size: 14,
                          color: Colors.grey[600],
                        ),
                        const SizedBox(width: 4),
                        Text(
                          "${report["imageCount"]} photo${(report["imageCount"] as int) > 1 ? 's' : ''}",
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  
                  // Location
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.location_on,
                        size: 14,
                        color: Colors.grey[600],
                      ),
                      const SizedBox(width: 4),
                      Text(
                        "Location",
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              
              const SizedBox(height: 12),
              
              // Footer row
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _formatDateTime(report["timestamp"] as String),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[500],
                      ),
                    ),
                  ),
                  if (timeAgo.isNotEmpty)
                    Text(
                      timeAgo,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[500],
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImagePreview(List<String> imageUrls) {
    return Container(
      height: 100,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: imageUrls.length,
        itemBuilder: (context, index) {
          return Container(
            margin: const EdgeInsets.only(right: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                imageUrls[index],
                width: 100,
                height: 100,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return Container(
                    width: 100,
                    height: 100,
                    color: Colors.grey[200],
                    child: Center(
                      child: CircularProgressIndicator(
                        value: loadingProgress.expectedTotalBytes != null
                            ? loadingProgress.cumulativeBytesLoaded /
                                loadingProgress.expectedTotalBytes!
                            : null,
                      ),
                    ),
                  );
                },
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    width: 100,
                    height: 100,
                    color: Colors.grey[200],
                    child: const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.broken_image, color: Colors.grey),
                          SizedBox(height: 4),
                          Text(
                            "Image",
                            style: TextStyle(fontSize: 10, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildReportDetailsModal(Map<String, dynamic> report) {
    final imageUrls = (report["imageUrls"] as List).cast<String>();
    final hasImages = imageUrls.isNotEmpty;
    
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Header
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Color.fromRGBO(
              _getStatusColor(report["status"] as String).red,
              _getStatusColor(report["status"] as String).green,
              _getStatusColor(report["status"] as String).blue,
              0.1,
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.report,
                    color: _getStatusColor(report["status"] as String),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    "Report Details",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        
        // Content
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Status and Severity
                Row(
                  children: [
                    Expanded(
                      child: Card(
                        color: Color.fromRGBO(
                          _getStatusColor(report["status"] as String).red,
                          _getStatusColor(report["status"] as String).green,
                          _getStatusColor(report["status"] as String).blue,
                          0.1,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              Icon(
                                _getStatusIcon(report["status"] as String),
                                color: _getStatusColor(report["status"] as String),
                                size: 24,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                report["status"] as String,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: _getStatusColor(report["status"] as String),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Card(
                        color: Color.fromRGBO(
                          _getSeverityColor(report["severity"] as double).red,
                          _getSeverityColor(report["severity"] as double).green,
                          _getSeverityColor(report["severity"] as double).blue,
                          0.1,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              Icon(
                                Icons.local_fire_department,
                                color: _getSeverityColor(report["severity"] as double),
                                size: 24,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                "Severity ${(report["severity"] as double).toInt()}/5",
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: _getSeverityColor(report["severity"] as double),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                
                const SizedBox(height: 20),
                
                // Description
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Description",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          report["description"] as String,
                          style: const TextStyle(fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                ),
                
                const SizedBox(height: 20),
                
                // Fire Details
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Fire Details",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildDetailRow("Fire Type", report["fireType"] as String, Icons.fireplace),
                        _buildDetailRow("Reported By", report["name"] as String, Icons.person),
                        _buildDetailRow("Contact", report["phone"] as String, Icons.phone),
                        _buildDetailRow("Device", report["device"] as String, Icons.devices),
                      ],
                    ),
                  ),
                ),
                
                const SizedBox(height: 20),
                
                // Images Section (Moved up for better visibility)
                if (hasImages) _buildImagesSection(imageUrls),
                
                // Location
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Location",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildDetailRow("Address", report["address"] as String, Icons.location_on),
                        _buildDetailRow("Coordinates", 
                          "${(report["latitude"] as double).toStringAsFixed(6)}, "
                          "${(report["longitude"] as double).toStringAsFixed(6)}", 
                          Icons.gps_fixed),
                        if ((report["accuracy"] as double) > 0)
                          _buildDetailRow("Accuracy", "${(report["accuracy"] as double).toStringAsFixed(1)}m", Icons.my_location),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _openLocationOnMap(
                              report["latitude"] as double,
                              report["longitude"] as double,
                            ),
                            icon: const Icon(Icons.map),
                            label: const Text("View on Map"),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                
                // Timestamp
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Report Information",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildDetailRow("Report ID", report["reportId"] as String, Icons.fingerprint),
                        _buildDetailRow("Submitted", _formatDateTime(report["timestamp"] as String), Icons.access_time),
                      ],
                    ),
                  ),
                ),
                
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
        
        // Action Buttons
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.grey[50],
            border: Border(top: BorderSide(color: Colors.grey[300]!)),
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    _shareReport(report);
                  },
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.share),
                      SizedBox(width: 8),
                      Text("Share"),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _openLocationOnMap(
                      report["latitude"] as double,
                      report["longitude"] as double,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.map),
                      SizedBox(width: 8),
                      Text("View on Map"),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildImagesSection(List<String> imageUrls) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Photos",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              "${imageUrls.length} photo${imageUrls.length > 1 ? 's' : ''}",
              style: const TextStyle(
                fontSize: 14,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 12),
            // Image Grid
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.2,
              ),
              itemCount: imageUrls.length,
              itemBuilder: (context, index) {
                return GestureDetector(
                  onTap: () {
                    // Show full screen image
                    _showFullScreenImage(imageUrls, index);
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      imageUrls[index],
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return Container(
                          color: Colors.grey[200],
                          child: Center(
                            child: CircularProgressIndicator(
                              value: loadingProgress.expectedTotalBytes != null
                                  ? loadingProgress.cumulativeBytesLoaded /
                                      loadingProgress.expectedTotalBytes!
                                  : null,
                            ),
                          ),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          color: Colors.grey[200],
                          child: const Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.broken_image, color: Colors.grey),
                                SizedBox(height: 8),
                                Text(
                                  "Failed to load",
                                  style: TextStyle(fontSize: 12, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            if (imageUrls.length > 1)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    // Show image gallery
                    _showImageGallery(imageUrls);
                  },
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.photo_library),
                      SizedBox(width: 8),
                      Text("View All Photos"),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showFullScreenImage(List<String> imageUrls, int initialIndex) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            PageView.builder(
              itemCount: imageUrls.length,
              controller: PageController(initialPage: initialIndex),
              itemBuilder: (context, index) {
                return InteractiveViewer(
                  panEnabled: true,
                  minScale: 0.5,
                  maxScale: 3,
                  child: Center(
                    child: Image.network(
                      imageUrls[index],
                      fit: BoxFit.contain,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return Center(
                          child: CircularProgressIndicator(
                            value: loadingProgress.expectedTotalBytes != null
                                ? loadingProgress.cumulativeBytesLoaded /
                                    loadingProgress.expectedTotalBytes!
                                : null,
                          ),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          color: Colors.black,
                          child: const Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.broken_image, color: Colors.white, size: 48),
                                SizedBox(height: 16),
                                Text(
                                  "Failed to load image",
                                  style: TextStyle(color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
            Positioned(
              top: 40,
              right: 20,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 30),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            if (imageUrls.length > 1)
              Positioned(
                bottom: 40,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        "${initialIndex + 1} / ${imageUrls.length}",
                        style: const TextStyle(color: Colors.white),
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

  void _showImageGallery(List<String> imageUrls) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.8,
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text(
              "All Photos",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: imageUrls.length,
                itemBuilder: (context, index) {
                  return GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      _showFullScreenImage(imageUrls, index);
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        imageUrls[index],
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            color: Colors.grey[200],
                            child: const Center(
                              child: Icon(Icons.broken_image, color: Colors.grey),
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text("Close"),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Colors.grey),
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
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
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

  void _shareReport(Map<String, dynamic> report) {
    String shareText = """
🔥 Fire Safety Report

📋 Report ID: ${report["reportId"]}
📝 Description: ${report["description"]}
🔥 Fire Type: ${report["fireType"]}
⚠️ Severity: ${(report["severity"] as double).toInt()}/5
📍 Status: ${report["status"]}
📍 Address: ${report["address"]}
📅 Submitted: ${_formatDateTime(report["timestamp"] as String)}
👤 Reported By: ${report["name"]}
📞 Contact: ${report["phone"]}

Stay safe! 🚒
    """;

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Share Report"),
        content: TextField(
          readOnly: true,
          controller: TextEditingController(text: shareText),
          maxLines: 15,
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
          ElevatedButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: shareText));
              _showSnackBar("Report details copied to clipboard!", Colors.green);
              Navigator.pop(context);
            },
            child: const Text("Copy"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text("📋 Report History"),
        backgroundColor: Colors.redAccent,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadReports,
            tooltip: "Refresh",
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.redAccent))
          : Column(
              children: [
                // Stats Summary
                _buildStatsSummary(),
                
                // Filter Chips
                _buildFilterChips(),
                
                // Reports List
                Expanded(
                  child: _reports.isEmpty
                      ? _buildEmptyState()
                      : _buildReportsList(),
                ),
              ],
            ),
    );
  }
}