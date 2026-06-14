// ignore_for_file: deprecated_member_use, unused_local_variable

// ignore: unused_import
import 'dart:typed_data';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class ViewReportPage extends StatefulWidget {
  const ViewReportPage({super.key});

  @override
  State<ViewReportPage> createState() => _ViewReportPageState();
}

class _ViewReportPageState extends State<ViewReportPage> {
  final DatabaseReference _reportsRef = FirebaseDatabase.instance.ref("reports");
  String _filterStatus = 'All';
  String _searchQuery = '';
  String _sortBy = 'Newest';
  String _timeFilter = 'All Time';
  DateTime? _selectedDate;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("📋 Fire Reports Dashboard"),
        backgroundColor: Colors.redAccent,
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            onPressed: _printAllReports,
            tooltip: 'Print All Reports',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFiltersSection(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => setState(() {}),
              child: _buildReportsList(),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showStats,
        backgroundColor: Colors.redAccent,
        icon: const Icon(Icons.analytics),
        label: const Text("Stats"),
      ),
    );
  }

  Widget _buildFiltersSection() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          TextField(
            decoration: InputDecoration(
              hintText: "Search reports...",
              prefixIcon: const Icon(Icons.search, color: Colors.grey),
              filled: true,
              fillColor: Colors.grey[100],
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            onChanged: (val) => setState(() => _searchQuery = val.toLowerCase()),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _timeFilter,
                      icon: const Icon(Icons.calendar_today, size: 20),
                      isExpanded: true,
                      items: [
                        'All Time',
                        'Today',
                        'Yesterday',
                        'This Week',
                        'Last Week',
                        'This Month',
                        'Last Month',
                        'This Year',
                        'Last Year',
                        'Custom Date'
                      ].map((timeFilter) => DropdownMenuItem(
                            value: timeFilter,
                            child: Text(timeFilter),
                          ))
                      .toList(),
                      onChanged: (value) {
                        if (value == 'Custom Date') {
                          _selectCustomDate();
                        } else {
                          setState(() => _timeFilter = value!);
                        }
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _filterStatus,
                      icon: const Icon(Icons.filter_list, size: 20),
                      isExpanded: true,
                      items: ['All', 'Pending', 'Received', 'Responding', 'Resolved']
                          .map((status) => DropdownMenuItem(
                                value: status,
                                child: Text(status),
                              ))
                          .toList(),
                      onChanged: (value) => setState(() => _filterStatus = value!),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _sortBy,
                      icon: const Icon(Icons.sort, size: 20),
                      isExpanded: true,
                      items: ['Newest', 'Oldest', 'Severity: High to Low', 'Severity: Low to High']
                          .map((sort) => DropdownMenuItem(
                                value: sort,
                                child: Text(sort),
                              ))
                          .toList(),
                      onChanged: (value) => setState(() => _sortBy = value!),
                    ),
                  ),
                ),
              ),
              if (_selectedDate != null) ...[
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.blue[50],
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.blue[100]!),
                  ),
                  child: Row(
                    children: [
                      Text(
                        DateFormat('MMM d, yyyy').format(_selectedDate!),
                        style: const TextStyle(fontSize: 12, color: Colors.blue),
                      ),
                      IconButton(
                        icon: const Icon(Icons.clear, size: 16, color: Colors.blue),
                        onPressed: () {
                          setState(() {
                            _selectedDate = null;
                            _timeFilter = 'All Time';
                          });
                        },
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _selectCustomDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
        _timeFilter = 'Custom Date';
      });
    }
  }

  Widget _buildReportsList() {
    return StreamBuilder(
      stream: _reportsRef.onValue,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: Colors.redAccent));
        }

        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 60, color: Colors.red),
                const SizedBox(height: 16),
                const Text(
                  "Error loading reports",
                  style: TextStyle(fontSize: 18, color: Colors.grey),
                ),
                const SizedBox(height: 8),
                Text(
                  snapshot.error.toString(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          );
        }

        if (!snapshot.hasData || snapshot.data?.snapshot.value == null) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.report_problem, size: 60, color: Colors.grey),
                SizedBox(height: 16),
                Text(
                  "No reports yet",
                  style: TextStyle(fontSize: 18, color: Colors.grey),
                ),
                Text(
                  "Reports will appear here when submitted",
                  style: TextStyle(fontSize: 14, color: Colors.grey),
                ),
              ],
            ),
          );
        }

        final data = snapshot.data!;
        final value = data.snapshot.value;

        if (value == null) {
          return const Center(child: Text('No reports found'));
        }

        try {
          final Map<dynamic, dynamic> reportsMap = value as Map<dynamic, dynamic>;
          final reports = <Map<String, dynamic>>[];

          reportsMap.forEach((key, value) {
            if (value != null) {
              final reportData = Map<String, dynamic>.from(value as Map<dynamic, dynamic>);
              reportData['id'] = key.toString();
              reports.add(reportData);
            }
          });

          List<Map<String, dynamic>> filteredReports = reports.where((report) {
            if (_filterStatus != 'All') {
              final reportStatus = report['status']?.toString() ?? 'Pending';
              if (reportStatus != _filterStatus) {
                return false;
              }
            }
            
            if (_timeFilter != 'All Time') {
              final timestamp = report['timestamp']?.toString();
              if (timestamp == null || timestamp.isEmpty) {
                return false;
              }
              
              final reportDate = DateTime.parse(timestamp);
              final now = DateTime.now();
              
              switch (_timeFilter) {
                case 'Today':
                  if (!_isSameDay(reportDate, now)) return false;
                  break;
                case 'Yesterday':
                  final yesterday = now.subtract(const Duration(days: 1));
                  if (!_isSameDay(reportDate, yesterday)) return false;
                  break;
                case 'This Week':
                  final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
                  if (reportDate.isBefore(startOfWeek)) return false;
                  break;
                case 'Last Week':
                  final startOfLastWeek = now.subtract(Duration(days: now.weekday + 6));
                  final endOfLastWeek = now.subtract(Duration(days: now.weekday));
                  if (reportDate.isBefore(startOfLastWeek) || reportDate.isAfter(endOfLastWeek)) return false;
                  break;
                case 'This Month':
                  if (reportDate.month != now.month || reportDate.year != now.year) return false;
                  break;
                case 'Last Month':
                  final lastMonth = now.month == 1 ? DateTime(now.year - 1, 12) : DateTime(now.year, now.month - 1);
                  if (reportDate.month != lastMonth.month || reportDate.year != lastMonth.year) return false;
                  break;
                case 'This Year':
                  if (reportDate.year != now.year) return false;
                  break;
                case 'Last Year':
                  if (reportDate.year != now.year - 1) return false;
                  break;
                case 'Custom Date':
                  if (_selectedDate != null && !_isSameDay(reportDate, _selectedDate!)) {
                    return false;
                  }
                  break;
              }
            }
            
            if (_searchQuery.isNotEmpty) {
              final name = report['name']?.toString().toLowerCase() ?? '';
              final email = report['email']?.toString().toLowerCase() ?? '';
              final description = report['description']?.toString().toLowerCase() ?? '';
              final fireType = report['fireType']?.toString().toLowerCase() ?? '';
              final status = report['status']?.toString().toLowerCase() ?? '';
              final phone = report['phone']?.toString().toLowerCase() ?? '';
              final location = report['location']?.toString().toLowerCase() ?? '';
              
              return name.contains(_searchQuery) ||
                     email.contains(_searchQuery) ||
                     description.contains(_searchQuery) ||
                     fireType.contains(_searchQuery) ||
                     status.contains(_searchQuery) ||
                     phone.contains(_searchQuery) ||
                     location.contains(_searchQuery);
            }
            
            return true;
          }).toList();

          filteredReports = _sortReports(filteredReports);

          if (filteredReports.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.search_off, size: 60, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    "No reports match your filters",
                    style: TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: filteredReports.length,
            itemBuilder: (context, index) {
              final report = filteredReports[index];
              return _buildReportCard(report);
            },
          );
        } catch (e) {
          debugPrint('Error parsing reports: $e');
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error, size: 60, color: Colors.red),
                const SizedBox(height: 16),
                Text(
                  "Error parsing data: $e",
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey),
                ),
              ],
            ),
          );
        }
      },
    );
  }

  bool _isSameDay(DateTime date1, DateTime date2) {
    return date1.year == date2.year &&
           date1.month == date2.month &&
           date1.day == date2.day;
  }

  List<Map<String, dynamic>> _sortReports(List<Map<String, dynamic>> reports) {
    switch (_sortBy) {
      case 'Newest':
        reports.sort((a, b) {
          final aTime = a['timestamp'] ?? '';
          final bTime = b['timestamp'] ?? '';
          return bTime.compareTo(aTime);
        });
        break;
      case 'Oldest':
        reports.sort((a, b) {
          final aTime = a['timestamp'] ?? '';
          final bTime = b['timestamp'] ?? '';
          return aTime.compareTo(bTime);
        });
        break;
      case 'Severity: High to Low':
        reports.sort((a, b) {
          final aSeverity = (a['severity'] ?? 1.0) as double;
          final bSeverity = (b['severity'] ?? 1.0) as double;
          return bSeverity.compareTo(aSeverity);
        });
        break;
      case 'Severity: Low to High':
        reports.sort((a, b) {
          final aSeverity = (a['severity'] ?? 1.0) as double;
          final bSeverity = (b['severity'] ?? 1.0) as double;
          return aSeverity.compareTo(bSeverity);
        });
        break;
    }
    return reports;
  }

  Widget _buildReportCard(Map<String, dynamic> report) {
    final String id = report['id'];
    final String name = report['name'] ?? 'Anonymous';
    final String email = report['email'] ?? '';
    final String phone = report['phone']?.toString() ?? '';
    final String description = report['description'] ?? 'No description provided.';
    final String status = report['status']?.toString() ?? 'Pending';
    final List<dynamic> imageUrls = report['imageUrls'] ?? (report['imageUrl'] != null ? [report['imageUrl']] : []);
    final String fireType = report['fireType']?.toString() ?? 'Unknown';
    final double severity = (report['severity'] ?? 1.0) as double;
    final String timestamp = report['timestamp']?.toString() ?? '';
    final String location = report['location']?.toString() ?? '';
    final double? latitude = report['latitude'] as double?;
    final double? longitude = report['longitude'] as double?;
    final bool hasImages = imageUrls.isNotEmpty;

    final formattedTime = timestamp.isNotEmpty
        ? DateFormat('MMM d, yyyy - HH:mm').format(DateTime.parse(timestamp))
        : 'Time unknown';

    final statusColor = _getStatusColor(status);
    final severityColor = _getSeverityColor(severity);
    final severityText = _getSeverityText(severity);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      elevation: 2,
      child: InkWell(
        onTap: () => _showReportDetails(report),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.person, size: 16, color: Colors.grey),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        if (phone.isNotEmpty)
                          Row(
                            children: [
                              const Icon(Icons.phone, size: 14, color: Colors.green),
                              const SizedBox(width: 6),
                              GestureDetector(
                                onTap: () => _showPhoneOptions(phone),
                                child: Text(
                                  phone,
                                  style: const TextStyle(
                                    color: Colors.blue,
                                    fontSize: 12,
                                    decoration: TextDecoration.underline,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        if (email.isNotEmpty && phone.isEmpty)
                          Row(
                            children: [
                              const Icon(Icons.email, size: 14, color: Colors.grey),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  email,
                                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: statusColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: statusColor.withOpacity(0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _getStatusIcon(status),
                          size: 14,
                          color: statusColor,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          status.toUpperCase(),
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 12),
              
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      fireType,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: severityColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: severityColor),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.local_fire_department,
                          size: 12,
                          color: severityColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Severity: $severityText',
                          style: TextStyle(
                            color: severityColor,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (hasImages) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.blue.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.photo,
                            size: 12,
                            color: Colors.blue,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${imageUrls.length} photo${imageUrls.length != 1 ? 's' : ''}',
                            style: const TextStyle(
                              color: Colors.blue,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              
              const SizedBox(height: 8),
              
              Row(
                children: [
                  const Icon(Icons.access_time, size: 14, color: Colors.grey),
                  const SizedBox(width: 6),
                  Text(
                    formattedTime,
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const Spacer(),
                  if (latitude != null && longitude != null)
                    IconButton(
                      icon: const Icon(Icons.map, size: 18, color: Colors.blue),
                      onPressed: () => _openMap(latitude, longitude),
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      tooltip: 'View on Map',
                    ),
                  IconButton(
                    icon: const Icon(Icons.print, size: 18, color: Colors.purple),
                    onPressed: () => _printSingleReport(report),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Print Report',
                  ),
                ],
              ),
              
              if (location.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.location_on, size: 14, color: Colors.grey),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        location,
                        style: const TextStyle(color: Colors.grey, fontSize: 12),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
              
              const SizedBox(height: 12),
              
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14),
              ),
              
              const SizedBox(height: 12),
              
              // **ENHANCED: Image Preview Section**
              if (hasImages)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Incident Images:',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.blueGrey,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 120, // Increased height for better visibility
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: imageUrls.length,
                        itemBuilder: (context, index) {
                          final imageUrl = imageUrls[index].toString();
                          return Container(
                            margin: EdgeInsets.only(
                              right: 12,
                              left: index == 0 ? 0 : 0,
                            ),
                            width: 150, // Increased width
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey[300]!),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Stack(
                                children: [
                                  // Image with better error handling
                                  Image.network(
                                    imageUrl,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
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
                                        color: Colors.grey[200],
                                        child: const Center(
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Icon(Icons.broken_image, color: Colors.grey),
                                              SizedBox(height: 4),
                                              Text(
                                                'Failed to load',
                                                style: TextStyle(fontSize: 10),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  // Image index badge
                                  Positioned(
                                    top: 8,
                                    right: 8,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withOpacity(0.6),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '${index + 1}/${imageUrls.length}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              
              const SizedBox(height: 12),
              
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      value: status,
                      isExpanded: true,
                      underline: Container(),
                      items: const [
                        DropdownMenuItem(
                          value: 'Pending',
                          child: Text('Pending'),
                        ),
                        DropdownMenuItem(
                          value: 'Received',
                          child: Text('Mark as Received'),
                        ),
                        DropdownMenuItem(
                          value: 'Responding',
                          child: Text('Mark as Responding'),
                        ),
                        DropdownMenuItem(
                          value: 'Resolved',
                          child: Text('Mark as Resolved'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) _updateStatus(id, value);
                      },
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (phone.isNotEmpty)
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.phone, color: Colors.green),
                      tooltip: 'Contact Reporter',
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                          value: 'call',
                          child: Row(
                            children: [
                              Icon(Icons.call, color: Colors.green),
                              SizedBox(width: 8),
                              Text('Make Phone Call'),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'whatsapp',
                          child: Row(
                            children: [
                              Icon(Icons.chat, color: Colors.green),
                              SizedBox(width: 8),
                              Text('Open WhatsApp'),
                            ],
                          ),
                        ),
                      ],
                      onSelected: (value) {
                        if (value == 'call') {
                          _makePhoneCall(phone);
                        } else if (value == 'whatsapp') {
                          _openWhatsApp(phone);
                        }
                      },
                    ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _deleteReport(id),
                    tooltip: 'Delete Report',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPhoneOptions(String phone) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.phone, color: Colors.green),
              title: const Text('Make Phone Call'),
              subtitle: Text('Call $phone'),
              onTap: () {
                Navigator.pop(context);
                _makePhoneCall(phone);
              },
            ),
            ListTile(
              leading: const Icon(Icons.chat, color: Colors.green),
              title: const Text('Open WhatsApp'),
              subtitle: Text('Message $phone on WhatsApp'),
              onTap: () {
                Navigator.pop(context);
                _openWhatsApp(phone);
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy, color: Colors.grey),
              title: const Text('Copy Phone Number'),
              onTap: () {
                Navigator.pop(context);
                _copyPhoneNumber(phone);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showReportDetails(Map<String, dynamic> report) {
    final String name = report['name'] ?? 'Anonymous';
    final String email = report['email'] ?? '';
    final String phone = report['phone']?.toString() ?? '';
    final String description = report['description'] ?? 'No description provided.';
    final String status = report['status']?.toString() ?? 'Pending';
    final List<dynamic> imageUrls = report['imageUrls'] ?? (report['imageUrl'] != null ? [report['imageUrl']] : []);
    final String fireType = report['fireType']?.toString() ?? 'Unknown';
    final double severity = (report['severity'] ?? 1.0) as double;
    final String timestamp = report['timestamp']?.toString() ?? '';
    final String location = report['location']?.toString() ?? '';
    final double? latitude = report['latitude'] as double?;
    final double? longitude = report['longitude'] as double?;

    final formattedTime = timestamp.isNotEmpty
        ? DateFormat('MMMM d, yyyy - HH:mm:ss').format(DateTime.parse(timestamp))
        : 'Time unknown';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Report Details',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.print),
                  onPressed: () => _printSingleReport(report),
                  tooltip: 'Print Report',
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            _buildDetailRow('Reporter:', name),
            if (email.isNotEmpty) _buildDetailRow('Email:', email),
            if (phone.isNotEmpty) 
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 100,
                    child: Text(
                      'Phone:',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(phone),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            ElevatedButton.icon(
                              onPressed: () => _makePhoneCall(phone),
                              icon: const Icon(Icons.phone, size: 16),
                              label: const Text('Call'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              onPressed: () => _openWhatsApp(phone),
                              icon: const Icon(Icons.chat, size: 16),
                              label: const Text('WhatsApp'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF25D366),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            
            const Divider(height: 30),
            
            _buildDetailRow('Fire Type:', fireType),
            _buildDetailRow('Severity:', _getSeverityText(severity)),
            _buildDetailRow('Status:', status),
            _buildDetailRow('Reported on:', formattedTime),
            if (location.isNotEmpty) _buildDetailRow('Location:', location),
            if (latitude != null && longitude != null)
              _buildDetailRow('Coordinates:', '$latitude, $longitude'),
            
            const Divider(height: 30),
            
            const Text(
              'Description:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(description),
            
            // **ENHANCED: Images Gallery in Details View**
            if (imageUrls.isNotEmpty) ...[
              const Divider(height: 30),
              const Text(
                'Incident Images:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const SizedBox(height: 8),
              Text(
                '${imageUrls.length} image${imageUrls.length != 1 ? 's' : ''} provided by reporter',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const SizedBox(height: 12),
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
                  final imageUrl = imageUrls[index].toString();
                  return GestureDetector(
                    onTap: () => _showFullScreenImage(imageUrl, index, imageUrls),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey[300]!),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.network(
                              imageUrl,
                              fit: BoxFit.cover,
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
                                  color: Colors.grey[200],
                                  child: const Center(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.broken_image, color: Colors.grey, size: 40),
                                        SizedBox(height: 8),
                                        Text(
                                          'Image not available',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                            Positioned(
                              bottom: 0,
                              left: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [
                                      Colors.black.withOpacity(0.7),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                                child: Text(
                                  'Image ${index + 1}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
            
            const SizedBox(height: 30),
            
            Row(
              children: [
                if (phone.isNotEmpty)
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _makePhoneCall(phone),
                      icon: const Icon(Icons.phone),
                      label: const Text('Call Reporter'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                      ),
                    ),
                  ),
                if (phone.isNotEmpty) const SizedBox(width: 10),
                if (latitude != null && longitude != null)
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => _openMap(latitude, longitude),
                      icon: const Icon(Icons.map),
                      label: const Text('View on Map'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                      ),
                    ),
                  ),
                if (latitude != null && longitude != null) const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                    label: const Text('Close'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.grey[300],
                      foregroundColor: Colors.black,
                    ),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 20),
            const Divider(),
            const Text(
              'Update Status:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 12),
            DropdownButton<String>(
              value: status,
              isExpanded: true,
              items: const [
                DropdownMenuItem(
                  value: 'Pending',
                  child: Text('Pending'),
                ),
                DropdownMenuItem(
                  value: 'Received',
                  child: Text('Received'),
                ),
                DropdownMenuItem(
                  value: 'Responding',
                  child: Text('Responding'),
                ),
                DropdownMenuItem(
                  value: 'Resolved',
                  child: Text('Resolved'),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  _updateStatus(report['id'], value);
                  Navigator.pop(context);
                }
              },
            ),
            
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // **NEW: Full-screen image viewer**
  void _showFullScreenImage(String imageUrl, int index, List<dynamic> allImages) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: Stack(
          children: [
            // Full-screen image
            Container(
              width: double.infinity,
              height: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: Colors.black,
              ),
              child: InteractiveViewer(
                panEnabled: true,
                minScale: 0.5,
                maxScale: 4.0,
                child: Image.network(
                  imageUrl,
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
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.broken_image, color: Colors.white, size: 60),
                          const SizedBox(height: 16),
                          const Text(
                            'Failed to load image',
                            style: TextStyle(color: Colors.white),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'URL: ${imageUrl.substring(0, 50)}...',
                            style: const TextStyle(color: Colors.grey, fontSize: 10),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            
            // Close button
            Positioned(
              top: 16,
              right: 16,
              child: CircleAvatar(
                backgroundColor: Colors.black.withOpacity(0.5),
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
            
            // Image counter
            if (allImages.length > 1)
              Positioned(
                top: 16,
                left: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${index + 1}/${allImages.length}',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            
            // Navigation arrows for multiple images
            if (allImages.length > 1) ...[
              Positioned(
                left: 16,
                top: MediaQuery.of(context).size.height / 2 - 30,
                child: CircleAvatar(
                  backgroundColor: Colors.black.withOpacity(0.5),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: index > 0
                        ? () {
                            Navigator.pop(context);
                            _showFullScreenImage(allImages[index - 1].toString(), index - 1, allImages);
                          }
                        : null,
                  ),
                ),
              ),
              Positioned(
                right: 16,
                top: MediaQuery.of(context).size.height / 2 - 30,
                child: CircleAvatar(
                  backgroundColor: Colors.black.withOpacity(0.5),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_forward, color: Colors.white),
                    onPressed: index < allImages.length - 1
                        ? () {
                            Navigator.pop(context);
                            _showFullScreenImage(allImages[index + 1].toString(), index + 1, allImages);
                          }
                        : null,
                  ),
                ),
              ),
            ],
            
            // Download/Share button
            Positioned(
              bottom: 16,
              right: 16,
              child: CircleAvatar(
                backgroundColor: Colors.black.withOpacity(0.5),
                child: IconButton(
                  icon: const Icon(Icons.download, color: Colors.white),
                  onPressed: () => _downloadImage(imageUrl),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _downloadImage(String imageUrl) async {
    // For now, show a snackbar. You can implement actual download functionality
    // using packages like image_gallery_saver or permission_handler
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Downloading image: ${Uri.parse(imageUrl).pathSegments.last}'),
        backgroundColor: Colors.blue,
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  void _showStats() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('📊 Reports Statistics'),
        content: FutureBuilder<DataSnapshot>(
          future: _reportsRef.get(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            
            if (!snapshot.hasData) {
              return const Text('No data available');
            }
            
            final data = snapshot.data!.value;
            if (data == null) {
              return const Text('No reports found');
            }
            
            final Map<dynamic, dynamic> reportsMap = data as Map<dynamic, dynamic>;
            final reports = reportsMap.values.toList();
            
            final filteredReports = reports.where((report) {
              if (_timeFilter != 'All Time') {
                final timestamp = report['timestamp']?.toString();
                if (timestamp == null || timestamp.isEmpty) {
                  return false;
                }
                
                final reportDate = DateTime.parse(timestamp);
                final now = DateTime.now();
                
                switch (_timeFilter) {
                  case 'Today':
                    return _isSameDay(reportDate, now);
                  case 'Yesterday':
                    final yesterday = now.subtract(const Duration(days: 1));
                    return _isSameDay(reportDate, yesterday);
                  case 'This Week':
                    final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
                    return reportDate.isAfter(startOfWeek);
                  case 'This Month':
                    return reportDate.month == now.month && reportDate.year == now.year;
                  case 'This Year':
                    return reportDate.year == now.year;
                  default:
                    return true;
                }
              }
              return true;
            }).toList();
            
            final totalReports = filteredReports.length;
            final pendingCount = filteredReports.where((r) => 
              (r['status'] ?? 'Pending') == 'Pending').length;
            final receivedCount = filteredReports.where((r) => 
              (r['status'] ?? '') == 'Received').length;
            final respondingCount = filteredReports.where((r) => 
              (r['status'] ?? '') == 'Responding').length;
            final resolvedCount = filteredReports.where((r) => 
              (r['status'] ?? '') == 'Resolved').length;
            
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Period: $_timeFilter',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue),
                ),
                const SizedBox(height: 10),
                _buildStatItem('Total Reports:', totalReports.toString()),
                _buildStatItem('Pending:', pendingCount.toString()),
                _buildStatItem('Received:', receivedCount.toString()),
                _buildStatItem('Responding:', respondingCount.toString()),
                _buildStatItem('Resolved:', resolvedCount.toString()),
                const Divider(height: 20),
                Text(
                  'Last updated: ${DateFormat('MMM d, HH:mm').format(DateTime.now())}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            );
          },
        ),
        actions: [
          ElevatedButton(
            onPressed: () => _printStatistics(),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.print, size: 16),
                SizedBox(width: 8),
                Text('Print Stats'),
              ],
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Future<void> _updateStatus(String reportId, String newStatus) async {
    try {
      await _reportsRef.child(reportId).update({
        'status': newStatus,
        'updatedAt': ServerValue.timestamp,
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Status updated to "$newStatus"'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ Failed to update status: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteReport(String reportId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Delete Report"),
        content: const Text("Are you sure you want to delete this report? This action cannot be undone."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Delete"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _reportsRef.child(reportId).remove();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("🗑️ Report deleted successfully"),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text("❌ Failed to delete report: $e"),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _makePhoneCall(String phone) async {
    final url = Uri.parse('tel:$phone');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("❌ Cannot make phone call"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _openWhatsApp(String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final url = Uri.parse('https://wa.me/$cleanPhone');
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("❌ Cannot open WhatsApp"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _copyPhoneNumber(String phone) async {
    await Clipboard.setData(ClipboardData(text: phone));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("📋 Phone number copied to clipboard"),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _openMap(double lat, double lon) async {
    final url = Uri.parse("https://www.google.com/maps/search/?api=1&query=$lat,$lon");
    if (await canLaunchUrl(url)) {
      await launchUrl(url);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("❌ Cannot open map"),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _printSingleReport(Map<String, dynamic> report) async {
    final pdf = pw.Document();
    
    final String name = report['name'] ?? 'Anonymous';
    final String email = report['email'] ?? '';
    final String phone = report['phone']?.toString() ?? '';
    final String description = report['description'] ?? 'No description provided.';
    final String status = report['status']?.toString() ?? 'Pending';
    final String fireType = report['fireType']?.toString() ?? 'Unknown';
    final double severity = (report['severity'] ?? 1.0) as double;
    final String timestamp = report['timestamp']?.toString() ?? '';
    final String location = report['location']?.toString() ?? '';
    final double? latitude = report['latitude'] as double?;
    final double? longitude = report['longitude'] as double?;
    final List<dynamic> imageUrls = report['imageUrls'] ?? (report['imageUrl'] != null ? [report['imageUrl']] : []);
    
    final formattedTime = timestamp.isNotEmpty
        ? DateFormat('MMMM d, yyyy - HH:mm:ss').format(DateTime.parse(timestamp))
        : 'Time unknown';
    
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Header(
                level: 0,
                child: pw.Text(
                  'Fire Incident Report',
                  style: pw.TextStyle(
                    fontSize: 24,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.SizedBox(height: 20),
              pw.Text(
                'Report ID: ${report['id']}',
                style: pw.TextStyle(fontSize: 12, color: PdfColors.grey),
              ),
              pw.Divider(),
              pw.SizedBox(height: 10),
              
              pw.Text(
                'Reporter Information:',
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 10),
              pw.Row(
                children: [
                  pw.Text('Name: ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  pw.Text(name),
                ],
              ),
              pw.SizedBox(height: 5),
              pw.Row(
                children: [
                  pw.Text('Email: ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  pw.Text(email.isNotEmpty ? email : 'Not provided'),
                ],
              ),
              pw.SizedBox(height: 5),
              pw.Row(
                children: [
                  pw.Text('Phone: ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  pw.Text(phone.isNotEmpty ? phone : 'Not provided'),
                ],
              ),
              
              pw.SizedBox(height: 20),
              
              pw.Text(
                'Report Details:',
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 10),
              _buildPdfDetailRow('Fire Type:', fireType),
              _buildPdfDetailRow('Severity:', _getSeverityText(severity)),
              _buildPdfDetailRow('Status:', status),
              _buildPdfDetailRow('Reported on:', formattedTime),
              if (location.isNotEmpty) _buildPdfDetailRow('Location:', location),
              if (latitude != null && longitude != null) 
                _buildPdfDetailRow('Coordinates:', '$latitude, $longitude'),
              
              pw.SizedBox(height: 20),
              
              pw.Text(
                'Description:',
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 10),
              pw.Text(description),
              
              if (imageUrls.isNotEmpty) ...[
                pw.SizedBox(height: 20),
                pw.Text(
                  'Attached Images: ${imageUrls.length}',
                  style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 10),
                pw.Text(
                  'Images are stored at:',
                  style: pw.TextStyle(fontSize: 10, color: PdfColors.grey),
                ),
                for (var i = 0; i < imageUrls.length; i++)
                  pw.Text(
                    'Image ${i + 1}: ${imageUrls[i]}',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
              ],
              
              pw.SizedBox(height: 30),
              
              pw.Divider(),
              pw.Text(
                'Generated on: ${DateFormat('MMMM d, yyyy - HH:mm:ss').format(DateTime.now())}',
                style: pw.TextStyle(fontSize: 10, color: PdfColors.grey),
              ),
            ],
          );
        },
      ),
    );
    
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
    );
  }

  pw.Widget _buildPdfDetailRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 100,
            child: pw.Text(
              label,
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Expanded(child: pw.Text(value)),
        ],
      ),
    );
  }

  Future<void> _printAllReports() async {
    final snapshot = await _reportsRef.get();
    if (!snapshot.exists) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("No reports to print"),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    
    final data = snapshot.value;
    if (data == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("No reports to print"),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    
    final Map<dynamic, dynamic> reportsMap = data as Map<dynamic, dynamic>;
    final reports = <Map<String, dynamic>>[];
    
    reportsMap.forEach((key, value) {
      if (value != null) {
        final reportData = Map<String, dynamic>.from(value as Map<dynamic, dynamic>);
        reportData['id'] = key.toString();
        reports.add(reportData);
      }
    });
    
    final pdf = pw.Document();
    
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Header(
                level: 0,
                child: pw.Text(
                  'Fire Reports Summary',
                  style: pw.TextStyle(
                    fontSize: 24,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Text(
                'Generated on: ${DateFormat('MMMM d, yyyy - HH:mm:ss').format(DateTime.now())}',
                style: pw.TextStyle(fontSize: 12, color: PdfColors.grey),
              ),
              pw.Text(
                'Total Reports: ${reports.length}',
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 20),
              
              pw.Table.fromTextArray(
                context: context,
                border: pw.TableBorder.all(),
                headers: ['ID', 'Name', 'Phone', 'Fire Type', 'Severity', 'Status', 'Date'],
                data: reports.map((report) {
                  final timestamp = report['timestamp']?.toString() ?? '';
                  final formattedDate = timestamp.isNotEmpty
                      ? DateFormat('MM/dd/yy').format(DateTime.parse(timestamp))
                      : 'N/A';
                  
                  return [
                    report['id'].toString().substring(0, 8),
                    report['name'] ?? 'Anonymous',
                    report['phone']?.toString() ?? 'N/A',
                    report['fireType'] ?? 'Unknown',
                    _getSeverityText(report['severity'] ?? 1.0),
                    report['status'] ?? 'Pending',
                    formattedDate,
                  ];
                }).toList(),
              ),
              
              pw.SizedBox(height: 30),
              
              pw.Text(
                'Statistics:',
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 10),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Total Reports:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  pw.Text(reports.length.toString()),
                ],
              ),
              pw.SizedBox(height: 5),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Pending:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  pw.Text(reports.where((r) => (r['status'] ?? 'Pending') == 'Pending').length.toString()),
                ],
              ),
              pw.SizedBox(height: 5),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Resolved:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  pw.Text(reports.where((r) => (r['status'] ?? '') == 'Resolved').length.toString()),
                ],
              ),
            ],
          );
        },
      ),
    );
    
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
    );
  }

  Future<void> _printStatistics() async {
    final snapshot = await _reportsRef.get();
    if (!snapshot.exists) {
      return;
    }
    
    final data = snapshot.value;
    if (data == null) {
      return;
    }
    
    final Map<dynamic, dynamic> reportsMap = data as Map<dynamic, dynamic>;
    final reports = reportsMap.values.toList();
    
    final filteredReports = reports.where((report) {
      if (_timeFilter != 'All Time') {
        final timestamp = report['timestamp']?.toString();
        if (timestamp == null || timestamp.isEmpty) {
          return false;
        }
        
        final reportDate = DateTime.parse(timestamp);
        final now = DateTime.now();
        
        switch (_timeFilter) {
          case 'Today':
            return _isSameDay(reportDate, now);
          case 'This Week':
            final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
            return reportDate.isAfter(startOfWeek);
          case 'This Month':
            return reportDate.month == now.month && reportDate.year == now.year;
          case 'This Year':
            return reportDate.year == now.year;
          default:
            return true;
        }
      }
      return true;
    }).toList();
    
    final pdf = pw.Document();
    
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Header(
                level: 0,
                child: pw.Text(
                  'Fire Reports Statistics',
                  style: pw.TextStyle(
                    fontSize: 24,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Text(
                'Period: $_timeFilter',
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
              ),
              pw.Text(
                'Generated on: ${DateFormat('MMMM d, yyyy - HH:mm:ss').format(DateTime.now())}',
                style: pw.TextStyle(fontSize: 12, color: PdfColors.grey),
              ),
              pw.SizedBox(height: 30),
              
              pw.Text(
                'Summary Statistics:',
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 20),
              
              _buildPdfStatItem('Total Reports:', filteredReports.length.toString()),
              _buildPdfStatItem('Pending:', filteredReports.where((r) => 
                (r['status'] ?? 'Pending') == 'Pending').length.toString()),
              _buildPdfStatItem('Received:', filteredReports.where((r) => 
                (r['status'] ?? '') == 'Received').length.toString()),
              _buildPdfStatItem('Responding:', filteredReports.where((r) => 
                (r['status'] ?? '') == 'Responding').length.toString()),
              _buildPdfStatItem('Resolved:', filteredReports.where((r) => 
                (r['status'] ?? '') == 'Resolved').length.toString()),
              
              pw.SizedBox(height: 30),
              
              pw.Text(
                'Status Distribution:',
                style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 10),
              
              for (final status in ['Pending', 'Received', 'Responding', 'Resolved'])
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 8),
                  child: pw.Row(
                    children: [
                      pw.Container(
                        width: 100,
                        child: pw.Text(status),
                      ),
                      pw.Expanded(
                        child: pw.Container(
                          height: 20,
                          decoration: pw.BoxDecoration(
                            color: PdfColors.grey300,
                            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                          ),
                          child: pw.Center(
                            child: pw.Text(
                              filteredReports.where((r) => (r['status'] ?? 'Pending') == status).length.toString(),
                              style: pw.TextStyle(color: PdfColors.black, fontSize: 10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
    
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
    );
  }

  pw.Widget _buildPdfStatItem(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 6),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(color: PdfColors.grey)),
          pw.Text(value, style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Pending':
        return Colors.blue;
      case 'Responding':
        return Colors.orange;
      case 'Resolved':
        return Colors.green;
      default:
        return Colors.redAccent;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'Pending':
        return Icons.pending;
      case 'Responding':
        return Icons.directions_run;
      case 'Resolved':
        return Icons.check_circle;
      default:
        return Icons.report_problem;
    }
  }

  Color _getSeverityColor(double severity) {
    if (severity >= 4) return Colors.red;
    if (severity >= 3) return Colors.orange;
    return Colors.green;
  }

  String _getSeverityText(double severity) {
    if (severity >= 4) return 'Critical (${severity.toInt()}/5)';
    if (severity >= 3) return 'High (${severity.toInt()}/5)';
    if (severity >= 2) return 'Medium (${severity.toInt()}/5)';
    return 'Low (${severity.toInt()}/5)';
  }
}