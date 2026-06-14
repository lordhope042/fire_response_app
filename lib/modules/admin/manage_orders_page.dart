// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';

class ManageOrdersPage extends StatefulWidget {
  const ManageOrdersPage({super.key});

  @override
  State<ManageOrdersPage> createState() => _ManageOrdersPageState();
}

class _ManageOrdersPageState extends State<ManageOrdersPage> {
  final DatabaseReference _ordersRef = FirebaseDatabase.instance.ref("orders");
  String _filterStatus = 'All';
  String _searchQuery = '';

  Future<void> _updateStatus(String orderId, String newStatus) async {
    bool confirm = await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Confirm Status Change"),
        content: Text("Mark this order as $newStatus?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Yes"),
          ),
        ],
      ),
    ) ?? false;

    if (!confirm) return;

    try {
      await _ordersRef.child(orderId).update({
        'status': newStatus.toLowerCase(),
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Order marked as $newStatus'),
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

  void _showOrderDetails(Map<String, dynamic> order) {
    List<Map<String, dynamic>> items = [];
    
    try {
      final dynamic itemsData = order['items'];
      if (itemsData is List) {
        items = itemsData.map((item) {
          if (item is Map<String, dynamic>) {
            return item;
          } else if (item is Map<dynamic, dynamic>) {
            return Map<String, dynamic>.from(item);
          }
          return <String, dynamic>{};
        }).where((item) => item.isNotEmpty).toList();
      }
    } catch (e) {
      debugPrint('Error parsing items: $e');
    }
    
    final String orderId = order['key'] ?? '';
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _buildOrderDetails(order, items, orderId),
    );
  }

  Widget _buildOrderDetails(Map<String, dynamic> order, List<Map<String, dynamic>> items, String orderId) {
    final total = (order['total'] as num?)?.toDouble() ?? 0.0;
    final timestamp = order['timestamp'] as int? ?? DateTime.now().millisecondsSinceEpoch;
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final formattedDate = DateFormat('MMM dd, yyyy - hh:mm a').format(date);
    final status = order['status']?.toString().toLowerCase() ?? 'pending';
    final statusColor = _getStatusColor(status);
    final reference = order['reference']?.toString() ?? 'N/A';
    final paymentMethod = order['paymentMethod']?.toString() ?? 'Unknown';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Order Details',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  // ignore: duplicate_ignore
                  // ignore: deprecated_member_use
                  color: statusColor.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status.toUpperCase(),
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text('Reference: $reference', style: const TextStyle(color: Colors.grey)),
          Text('Date: $formattedDate', style: const TextStyle(color: Colors.grey)),
          Text('Payment: $paymentMethod', style: const TextStyle(color: Colors.grey)),
          
          const Divider(height: 30),
          
          const Text(
            'Order Items',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 10),
          
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text('No items in this order'),
            )
          else
            ...items.map((item) {
              final quantity = (item['quantity'] as num?)?.toInt() ?? 0;
              final price = (item['price'] as num?)?.toDouble() ?? 0.0;
              final itemTotal = price * quantity;
              
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    // Image
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: Colors.grey[200],
                      ),
                      child: item['imageUrl']?.toString().isNotEmpty == true
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                item['imageUrl'].toString(),
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Icon(Icons.image, color: Colors.grey),
                              ),
                            )
                          : const Icon(Icons.image, color: Colors.grey),
                    ),
                    const SizedBox(width: 12),
                    // Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item['name']?.toString() ?? 'Unknown Product',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '₦${price.toStringAsFixed(2)} × $quantity',
                            style: const TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                    // Total
                    Text(
                      '₦${itemTotal.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.redAccent,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          
          const Divider(height: 30),
          
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total:',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Text(
                '₦${total.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.redAccent,
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 30),
          
          // Status Update Section
          const Text(
            'Update Status:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 12),
          
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (status != 'pending')
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _updateStatus(orderId, 'pending');
                  },
                  style: ElevatedButton.styleFrom(
                    // ignore: duplicate_ignore
                    // ignore: deprecated_member_use
                    backgroundColor: Colors.orange.withOpacity(0.1),
                    foregroundColor: Colors.orange,
                  ),
                  child: const Text('Mark as Pending'),
                ),
              if (status != 'paid')
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _updateStatus(orderId, 'paid');
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.withOpacity(0.1),
                    foregroundColor: Colors.blue,
                  ),
                  child: const Text('Mark as Paid'),
                ),
              if (status != 'delivered')
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _updateStatus(orderId, 'delivered');
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.withOpacity(0.1),
                    foregroundColor: Colors.green,
                  ),
                  child: const Text('Mark as Delivered'),
                ),
              if (status != 'cancelled')
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _updateStatus(orderId, 'cancelled');
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.withOpacity(0.1),
                    foregroundColor: Colors.red,
                  ),
                  child: const Text('Cancel Order'),
                ),
            ],
          ),
          
          const SizedBox(height: 20),
          
          // Close Button
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.grey[300],
                foregroundColor: Colors.black87,
              ),
              child: const Text('Close'),
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'paid':
        return Colors.blue;
      case 'delivered':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Icons.pending;
      case 'paid':
        return Icons.payment;
      case 'delivered':
        return Icons.check_circle;
      case 'cancelled':
        return Icons.cancel;
      default:
        return Icons.shopping_bag;
    }
  }

  String _formatTimestamp(int timestamp) {
    try {
      final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
      final now = DateTime.now();
      final difference = now.difference(date);
      
      if (difference.inDays > 7) {
        return DateFormat('MMM d, yyyy').format(date);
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
      return 'Date unknown';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Manage Orders"),
        backgroundColor: Colors.redAccent,
        centerTitle: true,
      ),
      body: Column(
        children: [
          // Filter Section
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Search Bar
                TextField(
                  decoration: InputDecoration(
                    hintText: "Search by product name or reference...",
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
                
                // Status Filter
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['All', 'Pending', 'Paid', 'Delivered', 'Cancelled'].map((status) {
                      final selected = _filterStatus == status;
                      return Container(
                        margin: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(status),
                          selected: selected,
                          selectedColor: Colors.redAccent,
                          backgroundColor: Colors.grey[200],
                          labelStyle: TextStyle(
                            color: selected ? Colors.white : Colors.black87,
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) => setState(() => _filterStatus = status),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          
          // Orders List
          Expanded(
            child: StreamBuilder<DatabaseEvent>(
              stream: _ordersRef.onValue,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: Colors.redAccent));
                }

                if (snapshot.hasError) {
                  debugPrint('❌ Firebase error: ${snapshot.error}');
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline, size: 60, color: Colors.red),
                        const SizedBox(height: 16),
                        const Text(
                          "Error loading orders",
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

                if (!snapshot.hasData || snapshot.data!.snapshot.value == null) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.shopping_bag_outlined, size: 60, color: Colors.grey),
                        const SizedBox(height: 16),
                        const Text(
                          "No orders yet",
                          style: TextStyle(fontSize: 18, color: Colors.grey),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          "Orders will appear here when customers make purchases",
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey, fontSize: 14),
                        ),
                      ],
                    ),
                  );
                }

                try {
                  final data = snapshot.data!;
                  final DataSnapshot dataSnapshot = data.snapshot;
                  final value = dataSnapshot.value;
                  
                  debugPrint('📦 Firebase data type: ${value.runtimeType}');
                  
                  // Handle empty data
                  if (value == null) {
                    return const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.shopping_bag_outlined, size: 60, color: Colors.grey),
                          SizedBox(height: 16),
                          Text(
                            "No orders found",
                            style: TextStyle(fontSize: 18, color: Colors.grey),
                          ),
                        ],
                      ),
                    );
                  }
                  
                  // Check if data is a Map
                  if (value is! Map<dynamic, dynamic>) {
                    debugPrint('❌ Expected Map but got ${value.runtimeType}');
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.error, size: 60, color: Colors.red),
                          const SizedBox(height: 16),
                          Text(
                            'Unexpected data format: ${value.runtimeType}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    );
                  }

                  final Map<dynamic, dynamic> ordersMap = value;
                  final orders = <Map<String, dynamic>>[];

                  debugPrint('📊 Total orders in database: ${ordersMap.length}');
                  
                  ordersMap.forEach((key, value) {
                    try {
                      debugPrint('🔄 Processing order key: $key');
                      debugPrint('🔍 Value type: ${value.runtimeType}');
                      
                      // Check if value is a Map (has order data) or just a string/number (invalid data)
                      if (value != null && value is Map<dynamic, dynamic>) {
                        final order = Map<String, dynamic>.from(value);
                        order['key'] = key.toString();
                        
                        // Validate and fix order data
                        _validateOrderData(order, key.toString());
                        
                        // Only add if it has valid order data (not just an empty ID)
                        if (order.containsKey('status') || order.containsKey('items')) {
                          orders.add(order);
                          debugPrint('✅ Added order: ${order['reference'] ?? 'No reference'}');
                        } else {
                          debugPrint('⚠️ Order $key has no order data, skipping');
                        }
                      } else if (value != null) {
                        debugPrint('⚠️ Order $key has non-Map value: $value (type: ${value.runtimeType})');
                      } else {
                        debugPrint('⚠️ Order $key has null value');
                      }
                    } catch (e) {
                      debugPrint('❌ Error parsing order $key: $e');
                      debugPrint('Value type: ${value?.runtimeType}');
                    }
                  });

                  debugPrint('🎯 Valid orders parsed: ${orders.length}');

                  // Filter orders
                  final filteredOrders = orders.where((order) {
                    // Filter by status
                    if (_filterStatus != 'All') {
                      final orderStatus = order['status']?.toString().toLowerCase() ?? 'pending';
                      final filterStatus = _filterStatus.toLowerCase();
                      
                      return orderStatus == filterStatus;
                    }
                    
                    // Filter by search query
                    if (_searchQuery.isNotEmpty) {
                      final items = (order['items'] as List<dynamic>? ?? []);
                      final hasMatchingItem = items.any((item) {
                        if (item is Map<String, dynamic>) {
                          final productName = item['name']?.toString().toLowerCase() ?? '';
                          return productName.contains(_searchQuery);
                        }
                        return false;
                      });
                      
                      final reference = order['reference']?.toString().toLowerCase() ?? '';
                      return hasMatchingItem || reference.contains(_searchQuery);
                    }
                    
                    return true;
                  }).toList();

                  debugPrint('🔍 Filtered orders: ${filteredOrders.length}');

                  // Sort by timestamp (newest first)
                  filteredOrders.sort((a, b) {
                    final aTime = a['timestamp'] ?? 0;
                    final bTime = b['timestamp'] ?? 0;
                    return bTime.compareTo(aTime);
                  });

                  if (filteredOrders.isEmpty) {
                    return const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.search_off, size: 60, color: Colors.grey),
                          SizedBox(height: 16),
                          Text(
                            "No orders match your filters",
                            style: TextStyle(fontSize: 18, color: Colors.grey),
                          ),
                          SizedBox(height: 8),
                          Text(
                            "Try changing your search or filter",
                            style: TextStyle(color: Colors.grey, fontSize: 14),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: filteredOrders.length,
                    itemBuilder: (context, index) {
                      final order = filteredOrders[index];
                      final List<dynamic> itemsList = order['items'] as List<dynamic>? ?? [];
                      
                      // Convert items to List<Map<String, dynamic>>
                      final List<Map<String, dynamic>> items = itemsList.map((item) {
                        if (item is Map<String, dynamic>) {
                          return item;
                        } else if (item is Map<dynamic, dynamic>) {
                          return Map<String, dynamic>.from(item);
                        }
                        return <String, dynamic>{};
                      }).where((item) => item.isNotEmpty).toList();
                      
                      final total = (order['total'] as num?)?.toDouble() ?? 0.0;
                      final status = order['status']?.toString().toLowerCase() ?? 'pending';
                      final statusColor = _getStatusColor(status);
                      final timestamp = order['timestamp'] as int? ?? 0;
                      final reference = order['reference']?.toString() ?? 'N/A';
                      final paymentMethod = order['paymentMethod']?.toString() ?? 'Unknown';
                      final String orderId = order['key'] ?? '';
                      
                      // Calculate total items
                      final itemCount = items.fold(0, (sum, item) {
                        return sum + ((item['quantity'] as num?)?.toInt() ?? 0);
                      });

                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 2,
                        child: InkWell(
                          onTap: () => _showOrderDetails(order),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Order Header
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Order #$reference',
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            _formatTimestamp(timestamp),
                                            style: const TextStyle(
                                              color: Colors.grey,
                                              fontSize: 12,
                                            ),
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
                                
                                // Order Summary
                                Row(
                                  children: [
                                    // Payment Method
                                    Expanded(
                                      child: Row(
                                        children: [
                                          const Icon(Icons.payment, size: 16, color: Colors.grey),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              paymentMethod,
                                              style: const TextStyle(color: Colors.grey, fontSize: 12),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    
                                    // Item Count
                                    Expanded(
                                      child: Row(
                                        children: [
                                          const Icon(Icons.shopping_bag, size: 16, color: Colors.grey),
                                          const SizedBox(width: 6),
                                          Text(
                                            '$itemCount item${itemCount != 1 ? 's' : ''}',
                                            style: const TextStyle(color: Colors.grey, fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                
                                const SizedBox(height: 12),
                                
                                // Order Total
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Total:',
                                      style: TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                    Text(
                                      '₦${total.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.redAccent,
                                      ),
                                    ),
                                  ],
                                ),
                                
                                const SizedBox(height: 12),
                                
                                // Action Buttons
                                if (status != 'delivered' && status != 'cancelled')
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: () => _updateStatus(orderId, 'delivered'),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: Colors.green,
                                            side: const BorderSide(color: Colors.green),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                          ),
                                          icon: const Icon(Icons.check, size: 18),
                                          label: const Text('Mark Delivered'),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: () => _updateStatus(orderId, 'cancelled'),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: Colors.red,
                                            side: const BorderSide(color: Colors.red),
                                            shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                          ),
                                          icon: const Icon(Icons.close, size: 18),
                                          label: const Text('Cancel'),
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                } catch (e, stackTrace) {
                  debugPrint('❌ Error parsing orders: $e');
                  debugPrint('📋 Stack trace: $stackTrace');
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error, size: 60, color: Colors.red),
                        const SizedBox(height: 16),
                        const Text(
                          "Error loading orders",
                          style: TextStyle(fontSize: 18, color: Colors.grey),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          e.toString(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                      ],
                    ),
                  );
                }
              },
            ),
          ),
        ],
      ),
      // Add debug button
      floatingActionButton: FloatingActionButton(
        onPressed: _debugCheckOrders,
        backgroundColor: Colors.redAccent,
        child: const Icon(Icons.bug_report),
        tooltip: "Debug Orders",
      ),
    );
  }

  // Debug method to check orders
  Future<void> _debugCheckOrders() async {
    try {
      final snapshot = await _ordersRef.get();
      debugPrint('🔍 DEBUG: Checking orders in Firebase...');
      
      if (!snapshot.exists) {
        debugPrint('❌ No orders found in Firebase');
        return;
      }
      
      final data = snapshot.value as Map<dynamic, dynamic>;
      debugPrint('📊 Total order keys in Firebase: ${data.length}');
      
      int validOrders = 0;
      int invalidOrders = 0;
      
      data.forEach((key, value) {
        debugPrint('--- Order ID: $key ---');
        debugPrint('Value type: ${value.runtimeType}');
        
        if (value is Map<dynamic, dynamic>) {
          final order = Map<String, dynamic>.from(value);
          debugPrint('✅ Valid Map order');
          debugPrint('   Status: ${order['status']}');
          debugPrint('   Reference: ${order['reference']}');
          debugPrint('   Items: ${order['items'] is List ? (order['items'] as List).length : 'Not a list'}');
          validOrders++;
        } else {
          debugPrint('❌ Invalid order data: $value');
          invalidOrders++;
        }
        debugPrint('');
      });
      
      debugPrint('📈 Summary:');
      debugPrint('   Valid orders: $validOrders');
      debugPrint('   Invalid orders: $invalidOrders');
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Found $validOrders valid orders, $invalidOrders invalid'),
          backgroundColor: validOrders > 0 ? Colors.green : Colors.red,
        ),
      );
    } catch (e) {
      debugPrint('❌ Debug error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Debug error: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Helper method to validate and fix order data
  void _validateOrderData(Map<String, dynamic> order, String key) {
    try {
      // Ensure required fields exist
      if (!order.containsKey('status')) {
        order['status'] = 'pending';
        debugPrint('⚠️ Order $key missing status, defaulting to pending');
      }
      
      if (!order.containsKey('reference')) {
        order['reference'] = 'ORD-$key';
        debugPrint('⚠️ Order $key missing reference, generating one');
      }
      
      if (!order.containsKey('paymentMethod')) {
        order['paymentMethod'] = 'Unknown';
        debugPrint('⚠️ Order $key missing paymentMethod');
      }
      
      if (!order.containsKey('total')) {
        order['total'] = 0.0;
        debugPrint('⚠️ Order $key missing total, defaulting to 0');
      }
      
      if (!order.containsKey('timestamp')) {
        order['timestamp'] = DateTime.now().millisecondsSinceEpoch;
        debugPrint('⚠️ Order $key missing timestamp, using current time');
      }
      
      // Ensure items is a List
      if (!order.containsKey('items')) {
        order['items'] = [];
        debugPrint('⚠️ Order $key missing items, defaulting to empty list');
      } else if (order['items'] is! List) {
        debugPrint('⚠️ Order $key items is not a List, fixing...');
        order['items'] = [];
      }
      
    } catch (e) {
      debugPrint('❌ Error validating order $key: $e');
    }
  }
}