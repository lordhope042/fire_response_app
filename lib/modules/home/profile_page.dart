import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:http/http.dart' as http;
import 'package:fire_response_app/modules/auth/login_page.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart'; // Add this import

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final User? _user = FirebaseAuth.instance.currentUser;
  final DatabaseReference _db = FirebaseDatabase.instance.ref();
  final ImagePicker _picker = ImagePicker();

  bool _loading = true;
  bool _uploading = false;
  bool _isDark = false;

  String? _photoUrl;
  List<String> _tips = [];
  Map<String, dynamic>? _userData;

  // Cloudinary config
  static const String _cloudName = "db71hipuo";
  static const String _uploadPreset = "flutter_upload";

  @override
  void initState() {
    super.initState();
    _loadUserData();
    _loadSafetyTips();
  }

  // ==========================
  // LOAD USER DATA
  // ==========================
  Future<void> _loadUserData() async {
    if (_user == null) {
      setState(() => _loading = false);
      return;
    }
    
    setState(() => _loading = true);
    try {
      final snapshot = await _db.child("users/${_user.uid}").get();
      
      if (snapshot.exists && snapshot.value != null) {
        _userData = Map<String, dynamic>.from(snapshot.value as Map);
        _photoUrl = _userData?["photoUrl"] ?? _user.photoURL;
      } else {
        _photoUrl = _user.photoURL;
        _userData = {
          'name': _user.displayName ?? 'User',
          'email': _user.email ?? '',
          'phone': '',
          'role': 'user',
          'createdAt': DateTime.now().toIso8601String(),
        };
        
        // Create user profile if doesn't exist
        await _db.child("users/${_user.uid}").set(_userData);
      }
    } catch (e) {
      debugPrint("❌ Load user error: $e");
      _photoUrl = _user.photoURL;
      _userData = {
        'name': _user.displayName ?? 'User',
        'email': _user.email ?? '',
        'phone': '',
        'role': 'user',
      };
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  // ==========================
  // LOAD SAFETY TIPS
  // ==========================
  Future<void> _loadSafetyTips() async {
    try {
      final tipsRef = _db.child("safety_tips");
      final event = await tipsRef.once();
      
      if (event.snapshot.exists && event.snapshot.value != null) {
        final data = event.snapshot.value;
        if (data is Map<dynamic, dynamic>) {
          final tipsMap = Map<String, dynamic>.from(data);
          _tips = tipsMap.values.map((v) => v.toString()).toList();
        }
      } else {
        // Default safety tips
        _tips = [
          "🔥 Install smoke detectors on every level of your home",
          "🚒 Keep a fire extinguisher in kitchen and garage",
          "🚪 Plan and practice two escape routes from each room",
          "📱 Keep emergency numbers near phones",
          "🔌 Don't overload electrical outlets",
          "🛏️ Keep bedroom doors closed while sleeping",
          "🚬 Never smoke in bed",
          "🧯 Know how to use your fire extinguisher (PASS method)",
        ];
      }
    } catch (e) {
      debugPrint("⚠ Load tips error: $e");
      _tips = [
        "Keep a fire extinguisher in your kitchen",
        "Install smoke alarms in every room",
        "Plan two escape routes from every room"
      ];
    } finally {
      if (mounted) {
        setState(() {});
      }
    }
  }

  // ==========================
  // CLOUDINARY UPLOAD
  // ==========================
  Future<String?> _uploadToCloudinary(XFile file) async {
    final url = Uri.parse("https://api.cloudinary.com/v1_1/$_cloudName/image/upload");

    try {
      if (kIsWeb) {
        // For web: use bytes
        final bytes = await file.readAsBytes();
        final req = http.MultipartRequest("POST", url)
          ..fields["upload_preset"] = _uploadPreset
          ..files.add(http.MultipartFile.fromBytes(
            "file",
            bytes,
            filename: file.name,
          ));
        
        final res = await req.send();
        final body = await res.stream.bytesToString();
        final data = jsonDecode(body);

        if (res.statusCode >= 200 && res.statusCode < 300 && data["secure_url"] != null) {
          return data["secure_url"] as String;
        }
      } else {
        // For mobile: use file path
        final req = http.MultipartRequest("POST", url)
          ..fields["upload_preset"] = _uploadPreset
          ..files.add(await http.MultipartFile.fromPath("file", file.path));
        
        final res = await req.send();
        final body = await res.stream.bytesToString();
        final data = jsonDecode(body);

        if (res.statusCode >= 200 && res.statusCode < 300 && data["secure_url"] != null) {
          return data["secure_url"] as String;
        }
      }
      
      debugPrint("⚠ Cloudinary upload failed");
      return null;
    } catch (e) {
      debugPrint("❌ Cloudinary upload error: $e");
      return null;
    }
  }

  Future<void> _pickAndUploadPhoto() async {
    if (_user == null) {
      _showSnackBar("Please log in to change photo", Colors.orange);
      return;
    }

    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      
      if (picked == null) return;

      setState(() => _uploading = true);
      final uploadedUrl = await _uploadToCloudinary(picked);

      if (uploadedUrl == null) {
        throw Exception("Upload failed");
      }

      // Update Firebase Database
      await _db.child("users/${_user.uid}").update({
        "photoUrl": uploadedUrl,
        "updatedAt": DateTime.now().toIso8601String(),
      });

      // Try to update Firebase Auth (might fail for some providers)
      try {
        await _user.updatePhotoURL(uploadedUrl);
      } catch (e) {
        debugPrint("ℹ️ Could not update Auth photo URL: $e");
      }

      setState(() {
        _photoUrl = uploadedUrl;
        _uploading = false;
      });

      _showSnackBar("Profile picture updated successfully", Colors.green);
    } catch (e) {
      setState(() => _uploading = false);
      _showSnackBar("Photo update failed: ${e.toString()}", Colors.red);
    }
  }

  Future<void> _removePhoto() async {
    if (_user == null) return;
    
    try {
      await _db.child("users/${_user.uid}/photoUrl").remove();
      
      // Try to update Firebase Auth
      try {
        await _user.updatePhotoURL(null);
      } catch (e) {
        debugPrint("ℹ️ Could not remove Auth photo URL: $e");
      }
      
      setState(() => _photoUrl = null);
      _showSnackBar("Profile picture removed", Colors.green);
    } catch (e) {
      _showSnackBar("Remove failed: ${e.toString()}", Colors.red);
    }
  }

  // ==========================
  // ACCOUNT MANAGEMENT
  // ==========================
  Future<void> _sendPasswordReset() async {
    if (_user?.email == null) {
      _showSnackBar("No email associated with this account", Colors.orange);
      return;
    }
    
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: _user!.email!);
      _showSnackBar("Password reset email sent to ${_user.email}", Colors.green);
    } catch (e) {
      _showSnackBar("Failed to send reset email: ${e.toString()}", Colors.red);
    }
  }

  Future<void> _logout() async {
    try {
      await FirebaseAuth.instance.signOut();
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginPage()), 
          (route) => false,
        );
      }
    } catch (e) {
      _showSnackBar("Logout failed: ${e.toString()}", Colors.red);
    }
  }

  Future<void> _editProfile() async {
    final nameController = TextEditingController(text: _userData?['name'] ?? '');
    final phoneController = TextEditingController(text: _userData?['phone'] ?? '');

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Edit Profile"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: "Full Name",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneController,
              decoration: const InputDecoration(
                labelText: "Phone Number",
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.phone,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.trim().isEmpty) {
                _showSnackBar("Name cannot be empty", Colors.orange);
                return;
              }

              try {
                await _db.child("users/${_user!.uid}").update({
                  "name": nameController.text.trim(),
                  "phone": phoneController.text.trim(),
                  "updatedAt": DateTime.now().toIso8601String(),
                });

                // Update local state
                setState(() {
                  _userData?['name'] = nameController.text.trim();
                  _userData?['phone'] = phoneController.text.trim();
                });

                Navigator.pop(context);
                _showSnackBar("Profile updated successfully", Colors.green);
              } catch (e) {
                _showSnackBar("Update failed: ${e.toString()}", Colors.red);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
            ),
            child: const Text("Save", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ==========================
  // UI HELPERS
  // ==========================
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

  Future<void> _showPhotoOptionsSheet() async {
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                "Profile Photo",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: _isDark ? Colors.white : Colors.black,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.blue),
              title: const Text("Choose from gallery"),
              onTap: () {
                Navigator.pop(context);
                _pickAndUploadPhoto();
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Colors.green),
              title: const Text("Take a photo"),
              onTap: () async {
                Navigator.pop(context);
                final XFile? photo = await _picker.pickImage(
                  source: ImageSource.camera,
                  maxWidth: 1200,
                  maxHeight: 1200,
                  imageQuality: 90,
                );
                if (photo != null) {
                  setState(() => _uploading = true);
                  final uploadedUrl = await _uploadToCloudinary(photo);
                  if (uploadedUrl != null && _user != null) {
                    await _db.child("users/${_user.uid}").update({
                      "photoUrl": uploadedUrl,
                      "updatedAt": DateTime.now().toIso8601String(),
                    });
                    setState(() {
                      _photoUrl = uploadedUrl;
                      _uploading = false;
                    });
                    _showSnackBar("Profile picture updated", Colors.green);
                  }
                  setState(() => _uploading = false);
                }
              },
            ),
            if (_photoUrl != null)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text("Remove photo", style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(context);
                  _removePhoto();
                },
              ),
            const SizedBox(height: 8),
            Container(
              height: 4,
              margin: const EdgeInsets.symmetric(horizontal: 100),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildCard({
    required Widget child,
    EdgeInsets? padding,
  }) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      color: _isDark ? const Color(0xFF1E1E1E) : Colors.white,
      child: Padding(
        padding: padding ?? const EdgeInsets.all(20),
        child: child,
      ),
    );
  }

  Widget _buildEmergencyContact(String title, String number, String description) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      leading: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: Colors.redAccent.withAlpha(20),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.emergency,
          color: Colors.redAccent,
          size: 24,
        ),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 16,
          color: _isDark ? Colors.white : Colors.black,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            number,
            style: TextStyle(
              fontSize: 14,
              color: _isDark ? Colors.grey[400] : Colors.grey[700],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: TextStyle(
              fontSize: 12,
              color: _isDark ? Colors.grey[500] : Colors.grey[600],
            ),
          ),
        ],
      ),
      trailing: ElevatedButton(
        onPressed: () {
          // In a real app, you would use url_launcher
          _showSnackBar("Calling $title: $number", Colors.blue);
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.redAccent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        ),
        child: const Text(
          "Call",
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  // ==========================
  // BUILD METHOD
  // ==========================
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: _isDark ? const Color(0xFF121212) : Colors.grey[50],
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(
                color: Colors.redAccent,
                strokeWidth: 3,
              ),
              const SizedBox(height: 20),
              Text(
                "Loading profile...",
                style: TextStyle(
                  color: _isDark ? Colors.white70 : Colors.grey[600],
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final displayName = _userData?['name'] ?? _user?.displayName ?? "User";
    final email = _userData?['email'] ?? _user?.email ?? "No email";
    final phone = _userData?['phone'] ?? "Not set";
    final role = _userData?['role'] ?? "user";
    
    // Format joined date
    String joinedDate = "Recently";
    if (_userData?['createdAt'] != null) {
      try {
        final date = DateTime.parse(_userData!['createdAt']);
        joinedDate = DateFormat('MMM dd, yyyy').format(date);
      } catch (e) {
        debugPrint("Error formatting date: $e");
      }
    }

    return Scaffold(
      backgroundColor: _isDark ? const Color(0xFF121212) : Colors.grey[50],
      appBar: AppBar(
        backgroundColor: Colors.redAccent,
        title: const Text(
          "Profile & Safety",
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: _isDark ? "Switch to Light Mode" : "Switch to Dark Mode",
            icon: Icon(
              _isDark ? Icons.light_mode : Icons.dark_mode,
              color: Colors.white,
            ),
            onPressed: () {
              setState(() => _isDark = !_isDark);
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Profile Header Card
            _buildCard(
              child: Column(
                children: [
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      GestureDetector(
                        onTap: _showPhotoOptionsSheet,
                        child: CircleAvatar(
                          radius: 60,
                          backgroundColor: Colors.redAccent.withAlpha(30),
                          backgroundImage: _photoUrl != null
                              ? NetworkImage(_photoUrl!) as ImageProvider
                              : null,
                          child: _photoUrl == null
                              ? Icon(
                                  Icons.person,
                                  size: 50,
                                  color: Colors.redAccent,
                                )
                              : null,
                        ),
                      ),
                      if (_uploading)
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withAlpha(30),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.redAccent,
                              ),
                            ),
                          ),
                        )
                      else
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.redAccent,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.redAccent.withAlpha(100),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.camera_alt,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    displayName,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: _isDark ? Colors.white : Colors.black,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    email,
                    style: TextStyle(
                      fontSize: 14,
                      color: _isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.phone,
                        size: 16,
                        color: _isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                      const SizedBox(width: 6),
                      Text(
                        phone,
                        style: TextStyle(
                          fontSize: 14,
                          color: _isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                      const SizedBox(width: 20),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: role == 'admin'
                              ? Colors.redAccent.withAlpha(30)
                              : Colors.blue.withAlpha(30),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: role == 'admin'
                                ? Colors.redAccent.withAlpha(100)
                                : Colors.blue.withAlpha(100),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          role.toUpperCase(),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: role == 'admin'
                                ? Colors.redAccent
                                : Colors.blue,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "Member since $joinedDate",
                    style: TextStyle(
                      fontSize: 12,
                      color: _isDark ? Colors.grey[500] : Colors.grey[500],
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _editProfile,
                      icon: const Icon(Icons.edit, size: 18),
                      label: const Text("Edit Profile"),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Account Management
            _buildCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Account Management",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: _isDark ? Colors.white : Colors.black,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.blue.withAlpha(20),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.lock_outline, color: Colors.blue),
                    ),
                    title: Text(
                      "Change Password",
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _isDark ? Colors.white : Colors.black,
                      ),
                    ),
                    subtitle: Text(
                      "Send password reset email",
                      style: TextStyle(
                        color: _isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                    trailing: ElevatedButton(
                      onPressed: _sendPasswordReset,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text("Reset"),
                    ),
                  ),
                  const Divider(height: 20),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withAlpha(20),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.logout, color: Colors.redAccent),
                    ),
                    title: Text(
                      "Logout",
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _isDark ? Colors.white : Colors.black,
                      ),
                    ),
                    subtitle: Text(
                      "Sign out of your account",
                      style: TextStyle(
                        color: _isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                    trailing: ElevatedButton(
                      onPressed: _logout,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text("Logout"),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Emergency Contacts
            _buildCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.local_fire_department,
                        color: Colors.redAccent,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        "Emergency Contacts",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: _isDark ? Colors.white : Colors.black,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildEmergencyContact(
                    "National Fire Service",
                    "112",
                    "24/7 emergency response",
                  ),
                  _buildEmergencyContact(
                    "Police Emergency",
                    "122",
                    "Police assistance",
                  ),
                  _buildEmergencyContact(
                    "Ambulance Service",
                    "119",
                    "Medical emergencies",
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Safety Tips
            if (_tips.isNotEmpty)
              _buildCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.safety_check,
                          color: Colors.green,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          "Fire Safety Tips",
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: _isDark ? Colors.white : Colors.black,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ..._tips.map((tip) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.check_circle,
                            size: 18,
                            color: Colors.green,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              tip,
                              style: TextStyle(
                                fontSize: 14,
                                color: _isDark ? Colors.grey[300] : Colors.grey[700],
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),
                  ],
                ),
              ),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}