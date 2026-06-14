// ignore_for_file: deprecated_member_use

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

class ManageUserPage extends StatefulWidget {
  const ManageUserPage({super.key});

  @override
  State<ManageUserPage> createState() => _ManageUserPageState();
}

class _ManageUserPageState extends State<ManageUserPage> {
  final DatabaseReference _usersRef = FirebaseDatabase.instance.ref("users");
  final TextEditingController _searchController = TextEditingController();

  String? _roleFilter;
  String _sortOption = "az";

  // Pagination
  int _itemsPerPage = 10;
  int _currentPage = 1;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: const Text("Manage Users"),
        backgroundColor: Colors.redAccent,
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(120),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              children: [
                // Search
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: "Search by name or email",
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (_) => setState(() => _currentPage = 1),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _roleFilter,
                        items: const [
                          DropdownMenuItem(value: "user", child: Text("User")),
                          DropdownMenuItem(value: "responder", child: Text("Responder")),
                          DropdownMenuItem(value: "admin", child: Text("Admin")),
                        ],
                        onChanged: (v) => setState(() {
                          _roleFilter = v;
                          _currentPage = 1;
                        }),
                        decoration: InputDecoration(
                          hintText: "Filter by role",
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _sortOption,
                        items: const [
                          DropdownMenuItem(value: "az", child: Text("A → Z")),
                          DropdownMenuItem(value: "za", child: Text("Z → A")),
                          DropdownMenuItem(value: "newest", child: Text("Newest")),
                          DropdownMenuItem(value: "oldest", child: Text("Oldest")),
                          DropdownMenuItem(value: "role", child: Text("Sort by Role")),
                        ],
                        onChanged: (v) => setState(() {
                          _sortOption = v!;
                          _currentPage = 1;
                        }),
                        decoration: InputDecoration(
                          hintText: "Sort",
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      body: StreamBuilder<DatabaseEvent>(
        stream: _usersRef.onValue,
        builder: (context, snapshot) {
          // Show loading while connecting
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Colors.redAccent),
            );
          }

          // Show error if any
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error, color: Colors.red, size: 50),
                  const SizedBox(height: 16),
                  Text(
                    "Error loading users",
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    snapshot.error.toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          // Check if data exists
          if (!snapshot.hasData || snapshot.data!.snapshot.value == null) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.people_outline, size: 50, color: Colors.grey),
                  SizedBox(height: 16),
                  Text("No users found"),
                  SizedBox(height: 8),
                  Text(
                    "Check your database connection and rules",
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            );
          }

          // Get the data
          final data = snapshot.data!.snapshot.value;
          
          // Debug: Print what we received
          debugPrint("Firebase data type: ${data.runtimeType}");
          debugPrint("Firebase data: $data");

          // Handle different data types
          List<Map<String, dynamic>> users = [];

          try {
            if (data is Map<dynamic, dynamic>) {
              // Convert Map<dynamic, dynamic> to List<Map<String, dynamic>>
              data.forEach((key, value) {
                if (key != null && value != null && value is Map<dynamic, dynamic>) {
                  // ignore: unnecessary_cast
                  final userData = Map<String, dynamic>.from(value as Map<dynamic, dynamic>);
                  userData['uid'] = key.toString();
                  
                  // Parse createdAt
                  if (userData['createdAt'] != null) {
                    try {
                      userData['createdAt'] = DateTime.parse(userData['createdAt'].toString());
                    } catch (e) {
                      debugPrint("Error parsing createdAt for user $key: $e");
                      userData['createdAt'] = null;
                    }
                  }
                  
                  // Ensure all fields exist
                  final user = {
                    'uid': userData['uid'] ?? '',
                    'name': userData['name']?.toString() ?? '',
                    'email': userData['email']?.toString() ?? '',
                    'phone': userData['phone']?.toString() ?? '',
                    'role': userData['role']?.toString() ?? 'user',
                    'profileImage': userData['photoUrl']?.toString() ?? '',
                    'blocked': userData['blocked'] == true || 
                              userData['blocked']?.toString() == 'true',
                    'verified': userData['verified'] == true || 
                               userData['verified']?.toString() == 'true',
                    'lastLogin': userData['lastLogin']?.toString() ?? '',
                    'createdAt': userData['createdAt'],
                  };
                  
                  users.add(user);
                }
              });
            }
          } catch (e) {
            debugPrint("Error processing user data: $e");
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, color: Colors.orange, size: 50),
                  const SizedBox(height: 16),
                  const Text("Error processing user data"),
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

          if (users.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.people_outline, size: 50, color: Colors.grey),
                  SizedBox(height: 16),
                  Text("No users in database"),
                ],
              ),
            );
          }

          // Filter
          final search = _searchController.text.toLowerCase();
          List<Map<String, dynamic>> filteredUsers = users.where((u) {
            final matchesSearch = u["name"].toString().toLowerCase().contains(search) ||
                u["email"].toString().toLowerCase().contains(search);
            final matchesRole = _roleFilter == null || u["role"] == _roleFilter;
            return matchesSearch && matchesRole;
          }).toList();

          // Sort
          filteredUsers.sort((a, b) {
            switch (_sortOption) {
              case "az":
                return a["name"].toString().compareTo(b["name"].toString());
              case "za":
                return b["name"].toString().compareTo(a["name"].toString());
              case "role":
                return a["role"].toString().compareTo(b["role"].toString());
              case "newest":
                final bDate = b["createdAt"] as DateTime? ?? DateTime(1970);
                final aDate = a["createdAt"] as DateTime? ?? DateTime(1970);
                return bDate.compareTo(aDate);
              case "oldest":
                final aDate = a["createdAt"] as DateTime? ?? DateTime(1970);
                final bDate = b["createdAt"] as DateTime? ?? DateTime(1970);
                return aDate.compareTo(bDate);
              default:
                return 0;
            }
          });

          // Pagination
          final totalItems = filteredUsers.length;
          final totalPages = (totalItems / _itemsPerPage).ceil().clamp(1, totalItems > 0 ? totalItems : 1);
          _currentPage = _currentPage.clamp(1, totalPages);
          final start = (_currentPage - 1) * _itemsPerPage;
          final end = (start + _itemsPerPage).clamp(0, totalItems);
          final pageUsers = totalItems > 0 ? filteredUsers.sublist(start, end) : [];

          if (pageUsers.isEmpty && filteredUsers.isNotEmpty) {
            // This can happen if pagination math is off
            setState(() {
              _currentPage = 1;
            });
            return Container(); // Will rebuild with correct page
          }

          if (pageUsers.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.search_off, size: 50, color: Colors.grey),
                  SizedBox(height: 16),
                  Text("No matching users found"),
                  SizedBox(height: 8),
                  Text(
                    "Try changing your search or filter",
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            );
          }

          return Column(
            children: [
              // Show total count
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Total Users: ${users.length}",
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (filteredUsers.length != users.length)
                      Text(
                        "Filtered: ${filteredUsers.length}",
                        style: TextStyle(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
              
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(10),
                  itemCount: pageUsers.length,
                  itemBuilder: (context, index) {
                    final user = pageUsers[index];
                    final blocked = user["blocked"] as bool? ?? false;
                    final verified = user["verified"] as bool? ?? false;

                    return Card(
                      elevation: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        leading: CircleAvatar(
                          radius: 22,
                          backgroundColor: Colors.redAccent.withOpacity(0.1),
                          backgroundImage: (user["profileImage"] as String?)?.isNotEmpty == true
                              ? NetworkImage(user["profileImage"] as String)
                              : null,
                          child: (user["profileImage"] as String?)?.isEmpty != false
                              ? Text(
                                  (user["name"] as String).isNotEmpty
                                      ? (user["name"] as String)[0].toUpperCase()
                                      : "?",
                                  style: const TextStyle(
                                    color: Colors.redAccent,
                                    fontWeight: FontWeight.bold,
                                  ),
                                )
                              : null,
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                user["name"] as String,
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    decoration: blocked
                                        ? TextDecoration.lineThrough
                                        : null),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (verified)
                              const Padding(
                                padding: EdgeInsets.only(left: 5),
                                child: Icon(Icons.verified,
                                    color: Colors.blue, size: 18),
                              ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(user["email"] as String),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: _getRoleColor(user["role"] as String),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    (user["role"] as String).toUpperCase(),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                if (blocked)
                                  Container(
                                    margin: const EdgeInsets.only(left: 8),
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.red,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      "BLOCKED",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if ((user["lastLogin"] as String?)?.isNotEmpty == true)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  "Last login: ${user["lastLogin"]}",
                                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                                ),
                              ),
                          ],
                        ),
                        trailing: _buildPopupMenu(user),
                      ),
                    );
                  },
                ),
              ),
              
              // Pagination controls
              if (totalPages > 1)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withOpacity(0.1),
                        blurRadius: 10,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Previous page button
                      if (_currentPage > 1)
                        IconButton(
                          icon: const Icon(Icons.chevron_left),
                          onPressed: () => setState(() => _currentPage--),
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.grey[200],
                          ),
                        ),
                      
                      // Page numbers
                      Row(
                        children: List.generate(totalPages, (i) {
                          final page = i + 1;
                          // Show only limited page numbers for better UI
                          if (totalPages <= 7 || 
                              page == 1 || 
                              page == totalPages || 
                              (page >= _currentPage - 1 && page <= _currentPage + 1)) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: page == _currentPage
                                      ? Colors.redAccent
                                      : Colors.transparent,
                                  foregroundColor: page == _currentPage
                                      ? Colors.white
                                      : Colors.black,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 8),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                onPressed: () => setState(() => _currentPage = page),
                                child: Text("$page"),
                              ),
                            );
                          } else if ((page == _currentPage - 2 || page == _currentPage + 2) && totalPages > 7) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 4),
                              child: Text("..."),
                            );
                          }
                          return Container();
                        }).whereType<Widget>().toList(),
                      ),
                      
                      // Next page button
                      if (_currentPage < totalPages)
                        IconButton(
                          icon: const Icon(Icons.chevron_right),
                          onPressed: () => setState(() => _currentPage++),
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.grey[200],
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
  }

  Color _getRoleColor(String role) {
    switch (role) {
      case 'admin':
        return Colors.redAccent;
      case 'responder':
        return Colors.orange;
      case 'user':
      default:
        return Colors.blue;
    }
  }

  // Rest of your methods remain the same...
  PopupMenuButton<String> _buildPopupMenu(Map<String, dynamic> user) {
    final blocked = user["blocked"] as bool? ?? false;
    final verified = user["verified"] as bool? ?? false;
    
    return PopupMenuButton<String>(
      onSelected: (choice) {
        switch (choice) {
          case "Admin":
            _updateRole(user["uid"] as String, "admin");
            break;
          case "Responder":
            _updateRole(user["uid"] as String, "responder");
            break;
          case "User":
            _updateRole(user["uid"] as String, "user");
            break;
          case "Verify":
            _verifyUser(user["uid"] as String, true);
            break;
          case "Unverify":
            _verifyUser(user["uid"] as String, false);
            break;
          case "Block":
            _toggleBlock(user["uid"] as String, true);
            break;
          case "Unblock":
            _toggleBlock(user["uid"] as String, false);
            break;
          case "Reset":
            _resetPassword(user["email"] as String);
            break;
          case "Delete":
            _confirmDelete(user["uid"] as String, user["name"] as String);
            break;
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: user["role"] == "admin" ? "User" : "Admin",
          child: Text(user["role"] == "admin" ? "Make User" : "Make Admin"),
        ),
        PopupMenuItem(
          value: user["role"] == "responder" ? "User" : "Responder",
          child: Text(user["role"] == "responder" ? "Make User" : "Make Responder"),
        ),
        if (user["role"] != "user")
          const PopupMenuItem(value: "User", child: Text("Make User")),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: verified ? "Unverify" : "Verify",
          child: Row(
            children: [
              Icon(
                verified ? Icons.verified_outlined : Icons.verified,
                color: verified ? Colors.grey : Colors.blue,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(verified ? "Unverify" : "Verify"),
            ],
          ),
        ),
        PopupMenuItem(
          value: blocked ? "Unblock" : "Block",
          child: Row(
            children: [
              Icon(
                blocked ? Icons.lock_open : Icons.lock_outline,
                color: blocked ? Colors.green : Colors.red,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(blocked ? "Unblock" : "Block"),
            ],
          ),
        ),
        const PopupMenuItem(
          value: "Reset",
          child: Row(
            children: [
              Icon(Icons.lock_reset, size: 20),
              SizedBox(width: 8),
              Text("Reset Password"),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: "Delete",
          child: Row(
            children: [
              Icon(Icons.delete_outline, color: Colors.red, size: 20),
              SizedBox(width: 8),
              Text("Delete User", style: TextStyle(color: Colors.red)),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _updateRole(String uid, String role) async {
    try {
      await _usersRef.child(uid).update({"role": role});
      _snack("Role updated to $role");
    } catch (e) {
      _snack("Error updating role: $e");
    }
  }

  Future<void> _verifyUser(String uid, bool value) async {
    try {
      await _usersRef.child(uid).update({"verified": value});
      _snack(value ? "User Verified" : "Verification Removed");
    } catch (e) {
      _snack("Error updating verification: $e");
    }
  }

  Future<void> _toggleBlock(String uid, bool value) async {
    try {
      await _usersRef.child(uid).update({"blocked": value});
      _snack(value ? "User Blocked" : "User Unblocked");
    } catch (e) {
      _snack("Error updating block status: $e");
    }
  }

  Future<void> _resetPassword(String email) async {
    if (!email.contains("@")) {
      _snack("Invalid email");
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      _snack("Password reset sent to $email");
    } catch (e) {
      _snack("Error sending reset email: $e");
    }
  }

  void _confirmDelete(String uid, String name) {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == currentUid) {
      _snack("You cannot delete your own account");
      return;
    }

    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Delete User"),
        content: Text("Are you sure you want to delete $name?\n\nThis action cannot be undone."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(c);
              try {
                await _usersRef.child(uid).remove();
                _snack("User deleted successfully");
              } catch (e) {
                _snack("Error deleting user: $e");
              }
            },
            child: const Text("Delete"),
          ),
        ],
      ),
    );
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}