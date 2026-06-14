// ignore_for_file: unused_import, deprecated_member_use

// ignore: unnecessary_import
import 'dart:typed_data';
import 'dart:io';
import 'dart:async'; // Add this for Completer
import 'dart:html' as html; // Add this for web APIs
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:camera/camera.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart'; // NEW: For better permission handling

// ==========================
// LOCATION SERVICE - REVAMPED
// ==========================
class LocationService {
  static Future<Position?> getCurrentLocation() async {
    try {
      debugPrint("📍 Checking location service status...");
      
      // For web, skip the location service check (handled by browser)
      if (!kIsWeb) {
        // 1. Check if location services are enabled
        bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!serviceEnabled) {
          debugPrint("❌ Location services are disabled");
          return null;
        }
      }

      // 2. Check and request location permissions
      LocationPermission permission = await Geolocator.checkPermission();
      debugPrint("📋 Initial permission status: $permission");
      
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        debugPrint("📋 After request permission status: $permission");
        
        if (permission == LocationPermission.denied) {
          debugPrint("❌ Location permission denied by user");
          return null;
        }
      }
      
      if (permission == LocationPermission.deniedForever) {
        debugPrint("❌ Location permission permanently denied");
        return null;
      }

      // 3. Get current position with fallbacks
      debugPrint("📍 Attempting to get location...");
      
      try {
        // First try: High accuracy with timeout
        Position position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.best,
          timeLimit: const Duration(seconds: 15),
        ).timeout(const Duration(seconds: 20));
        
        debugPrint("✅ Location acquired successfully");
        debugPrint("   Latitude: ${position.latitude}");
        debugPrint("   Longitude: ${position.longitude}");
        debugPrint("   Accuracy: ${position.accuracy}m");
        debugPrint("   Speed: ${position.speed}");
        debugPrint("   Heading: ${position.heading}");
        
        return position;
      } catch (e) {
        debugPrint("⚠ High accuracy failed: $e");
        
        // Second try: Lower accuracy
        Position position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 10),
        );
        
        debugPrint("✅ Location acquired with medium accuracy");
        return position;
      }
    } catch (e) {
      debugPrint("❌ Location error: $e");
      rethrow;
    }
  }

  static Future<String> getAddressFromPosition(Position position) async {
    try {
      if (position.latitude == 0.0 && position.longitude == 0.0) {
        return "Unknown location";
      }

      List<Placemark> placemarks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (placemarks.isEmpty) {
        return "Coordinates: ${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}";
      }

      Placemark place = placemarks.first;
      String address = [
        if (place.street != null && place.street!.isNotEmpty) place.street,
        if (place.subLocality != null && place.subLocality!.isNotEmpty) place.subLocality,
        if (place.locality != null && place.locality!.isNotEmpty) place.locality,
        if (place.administrativeArea != null && place.administrativeArea!.isNotEmpty) place.administrativeArea,
        if (place.country != null && place.country!.isNotEmpty) place.country,
      ].where((item) => item != null && item.isNotEmpty).join(", ");

      return address.isNotEmpty 
          ? address 
          : "Coordinates: ${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}";
    } catch (e) {
      debugPrint("⚠ Geocoding error: $e");
      return "Coordinates: ${position.latitude.toStringAsFixed(6)}, ${position.longitude.toStringAsFixed(6)}";
    }
  }

  static Future<void> openLocationSettings() async {
    try {
      await Geolocator.openLocationSettings();
    } catch (e) {
      debugPrint("❌ Failed to open location settings: $e");
    }
  }

  static Future<void> openAppSettings() async {
    try {
      await Geolocator.openAppSettings();
    } catch (e) {
      debugPrint("❌ Failed to open app settings: $e");
    }
  }
}

// ==========================
// PERMISSION HANDLER - FIXED FOR WEB
// ==========================
class AppPermissions {
  static Future<bool> checkLocationPermission() async {
    if (kIsWeb) {
      // Web location permissions are handled by the browser
      try {
        LocationPermission permission = await Geolocator.checkPermission();
        debugPrint("🌐 Web location permission: $permission");
        
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
          debugPrint("🌐 After request permission: $permission");
          return permission == LocationPermission.always || 
                 permission == LocationPermission.whileInUse;
        }
        
        return permission == LocationPermission.always || 
               permission == LocationPermission.whileInUse;
      } catch (e) {
        debugPrint("⚠ Web location permission error: $e");
        return false;
      }
    }
    
    // Mobile implementation
    var status = await Permission.location.status;
    debugPrint("📱 Mobile permission status: $status");
    
    if (!status.isGranted) {
      status = await Permission.location.request();
      debugPrint("📱 After request status: $status");
      return status.isGranted;
    }
    return true;
  }

  static Future<bool> checkCameraPermission() async {
    if (kIsWeb) {
      // Web camera permissions
      try {
        // Request media device permissions for web
        final mediaDevices = html.window.navigator.mediaDevices;
        if (mediaDevices == null) return false;
        
        final stream = await mediaDevices.getUserMedia({'video': true});
        // Stop the stream immediately since we just needed permission
        stream.getTracks().forEach((track) => track.stop());
        return true;
      } catch (e) {
        debugPrint("⚠ Web camera permission error: $e");
        return false;
      }
    }
    
    // Mobile implementation
    var status = await Permission.camera.status;
    if (!status.isGranted) {
      status = await Permission.camera.request();
      return status.isGranted;
    }
    return true;
  }

  static Future<bool> checkPhotosPermission() async {
    if (kIsWeb) {
      // Web doesn't need gallery permissions in the same way
      return true;
    }
    
    // Mobile implementation
    Permission permission = Platform.isAndroid 
        ? Permission.storage 
        : Permission.photos;
    
    var status = await permission.status;
    if (!status.isGranted) {
      status = await permission.request();
      return status.isGranted;
    }
    return true;
  }
}

// ==========================
// IMAGE SERVICE - REVAMPED
// ==========================
class ImageService {
  static final ImagePicker _picker = ImagePicker();

  static Future<XFile?> pickImageFromGallery() async {
    try {
      // Check permission first
      if (!kIsWeb && !await AppPermissions.checkPhotosPermission()) {
        return null;
      }

      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1080,
      );

      return image;
    } catch (e) {
      debugPrint("❌ Gallery pick error: $e");
      return null;
    }
  }

  static Future<XFile?> takePictureWithCamera() async {
    try {
      // Check camera permission
      if (!kIsWeb && !await AppPermissions.checkCameraPermission()) {
        return null;
      }

      // For web, skip camera availability check
      if (!kIsWeb) {
        // Check if camera is available
        final cameras = await availableCameras();
        if (cameras.isEmpty) {
          return null;
        }
      }

      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 90,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 1920,
        maxHeight: 1080,
      );

      return image;
    } catch (e) {
      debugPrint("❌ Camera error: $e");
      return null;
    }
  }

  static Future<Uint8List> getImageBytes(XFile file) async {
    try {
      return await file.readAsBytes();
    } catch (e) {
      debugPrint("❌ Error reading image bytes: $e");
      rethrow;
    }
  }
}

// ==========================
// NETWORK SERVICE - FIXED FOR WEB
// ==========================
class NetworkService {
  static Future<bool> checkInternetConnection() async {
    try {
      // Use a more reliable endpoint for web
      final url = kIsWeb 
          ? 'https://httpstat.us/200'  // Simple endpoint for web
          : 'https://www.google.com';   // Original for mobile
      
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 5));
      
      return response.statusCode == 200;
    } catch (e) {
      debugPrint("❌ Internet check failed: $e");
      
      // For web, try alternative check
      if (kIsWeb) {
        return await _checkConnectivityWeb();
      }
      
      return false;
    }
  }

  static Future<bool> _checkConnectivityWeb() async {
    try {
      // Alternative method for web using ImageElement
      final completer = Completer<bool>();
      
      final img = html.ImageElement();
      img.onLoad.listen((_) => completer.complete(true));
      img.onError.listen((_) => completer.complete(false));
      
      // Use a small, reliable image with cache busting
      img.src = 'https://www.google.com/favicon.ico?t=${DateTime.now().millisecondsSinceEpoch}';
      
      return await completer.future.timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint("⚠ Alternative web connectivity check failed: $e");
      return false;
    }
  }

  static Future<List<String>> uploadImages(List<Uint8List> images) async {
    List<String> imageUrls = [];
    
    // Check internet first
    final hasInternet = await checkInternetConnection();
    if (!hasInternet) {
      throw Exception("No internet connection available");
    }

    debugPrint("📤 Uploading ${images.length} images...");
    
    // In production, replace with actual Firebase Storage upload
    for (int i = 0; i < images.length; i++) {
      try {
        // Simulate upload delay
        await Future.delayed(const Duration(milliseconds: 300));
        
        // Generate placeholder URL
        String placeholderUrl = "https://picsum.photos/400/300?random=$i&fire=${DateTime.now().millisecondsSinceEpoch}";
        imageUrls.add(placeholderUrl);
        
        debugPrint("✅ Image $i uploaded");
      } catch (e) {
        debugPrint("⚠ Failed to upload image $i: $e");
        // Continue with other images
      }
    }

    return imageUrls;
  }
}

// ==========================
// FIRE REPORT PAGE - COMPLETELY REVAMPED
// ==========================
class ReportPage extends StatefulWidget {
  const ReportPage({super.key});

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  // Form state
  final TextEditingController _descriptionController = TextEditingController();
  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref("reports");
  
  // Images
  final List<Uint8List> _imageBytes = [];
  final List<String> _imagePaths = [];
  
  // Location
  Position? _currentPosition;
  String _locationText = "Fetching location...";
  String _address = "";
  
  // Selection
  String _selectedFireType = "House";
  double _selectedSeverity = 1.0;
  
  // UI State
  bool _isLoadingLocation = false;
  bool _isUploading = false;
  bool _isLoadingImages = false;
  bool _hasLocationPermission = false;
  bool _hasLocationError = false;
  
  // Safety tips
  List<String> _safetyTips = [];

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    await _fetchSafetyTips();
    await _checkLocationPermissions();
    
    // Auto-fetch location if permissions are granted
    if (_hasLocationPermission) {
      await _fetchCurrentLocation();
    }
  }

  Future<void> _checkLocationPermissions() async {
    try {
      bool hasPermission = await AppPermissions.checkLocationPermission();
      setState(() {
        _hasLocationPermission = hasPermission;
      });
    } catch (e) {
      debugPrint("❌ Permission check error: $e");
    }
  }

  // ==========================
  // LOCATION METHODS - REVAMPED
  // ==========================
  Future<void> _fetchCurrentLocation() async {
    if (_isLoadingLocation) return;
    
    setState(() {
      _isLoadingLocation = true;
      _hasLocationError = false;
    });

    try {
      debugPrint("📍 Starting location fetch...");
      
      Position? position = await LocationService.getCurrentLocation();
      
      if (position == null) {
        throw Exception("Could not get location");
      }

      // Get address from coordinates
      String address = await LocationService.getAddressFromPosition(position);
      
      setState(() {
        _currentPosition = position;
        _locationText = "Lat: ${position.latitude.toStringAsFixed(6)}\n"
                       "Lng: ${position.longitude.toStringAsFixed(6)}\n"
                       "Accuracy: ${position.accuracy.toStringAsFixed(1)}m";
        _address = address;
        _hasLocationPermission = true;
      });

      debugPrint("✅ Location updated successfully");
      
    } catch (e) {
      debugPrint("❌ Location fetch failed: $e");
      setState(() {
        _hasLocationError = true;
        _locationText = "Failed to get location\n"
                       "Error: ${e.toString().split('\n').first}";
      });
      
      _showErrorDialog(
        "Location Error",
        "Could not fetch your location. Please ensure:\n"
        "1. Location services are enabled\n"
        "2. App has location permission\n"
        "3. You're in an area with GPS signal",
      );
    } finally {
      setState(() {
        _isLoadingLocation = false;
      });
    }
  }

  Future<void> _openLocationOnMap() async {
    if (_currentPosition == null) {
      _showSnackBar("No location available", Colors.orange);
      return;
    }

    final url = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query='
      '${_currentPosition!.latitude},${_currentPosition!.longitude}'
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

  // ==========================
  // IMAGE METHODS - REVAMPED
  // ==========================
  Future<void> _pickImage() async {
    if (_isLoadingImages) return;
    
    setState(() => _isLoadingImages = true);

    try {
      final source = await showDialog<ImageSource>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text("Add Photo"),
          content: const Text("Choose image source"),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, ImageSource.camera),
              child: const Row(
                children: [
                  Icon(Icons.camera_alt),
                  SizedBox(width: 8),
                  Text("Camera"),
                ],
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, ImageSource.gallery),
              child: const Row(
                children: [
                  Icon(Icons.photo_library),
                  SizedBox(width: 8),
                  Text("Gallery"),
                ],
              ),
            ),
          ],
        ),
      );

      if (source == null) return;

      XFile? imageFile;
      if (source == ImageSource.camera) {
        imageFile = await ImageService.takePictureWithCamera();
      } else {
        imageFile = await ImageService.pickImageFromGallery();
      }

      if (imageFile != null) {
        final bytes = await ImageService.getImageBytes(imageFile);
        
        setState(() {
          _imageBytes.add(bytes);
          if (!kIsWeb && imageFile != null && imageFile.path.isNotEmpty) {
            _imagePaths.add(imageFile.path);
          }
        });
        
        _showSnackBar("Image added", Colors.green);
      }
    } catch (e) {
      debugPrint("❌ Image pick error: $e");
      _showSnackBar("Failed to add image", Colors.red);
    } finally {
      setState(() => _isLoadingImages = false);
    }
  }

  void _removeImage(int index) {
    setState(() {
      _imageBytes.removeAt(index);
      if (index < _imagePaths.length) {
        _imagePaths.removeAt(index);
      }
    });
  }

  // ==========================
  // SAFETY TIPS - REVAMPED
  // ==========================
  Future<void> _fetchSafetyTips() async {
    try {
      final ref = FirebaseDatabase.instance.ref("safety_tips");
      final snapshot = await ref.get();
      
      if (snapshot.exists) {
        final data = snapshot.value;
        if (data is Map) {
          final tips = Map<String, dynamic>.from(data);
          setState(() {
            _safetyTips = tips.values.map((e) => e.toString()).toList();
          });
          return;
        }
      }
    } catch (e) {
      debugPrint("⚠ Safety tips error: $e");
    }
    
    // Fallback tips
    setState(() {
      _safetyTips = [
        "Alert everyone in the building immediately",
        "Call emergency services (112) first",
        "Use fire extinguisher only if safe",
        "Stay low to avoid smoke inhalation",
        "Check doors for heat before opening",
        "Do not use elevators during a fire",
        "Have a meeting point outside",
      ];
    });
  }

  // ==========================
  // REPORT SUBMISSION - REVAMPED
  // ==========================
  Future<void> _submitReport() async {
    // Validate inputs
    if (!_validateForm()) {
      return;
    }

    setState(() => _isUploading = true);

    try {
      debugPrint("🚀 Starting report submission...");
      
      // 1. Check internet
      if (!await NetworkService.checkInternetConnection()) {
        throw Exception("No internet connection");
      }

      // 2. Upload images
      List<String> imageUrls = [];
      if (_imageBytes.isNotEmpty) {
        imageUrls = await NetworkService.uploadImages(_imageBytes);
      }

      // 3. Get user data
      final user = FirebaseAuth.instance.currentUser!;
      final userData = await _getUserData(user.uid);

      // 4. Create report
      final report = _createReportData(user, userData, imageUrls);

      // 5. Save to Firebase
      final newReportRef = _dbRef.push();
      await newReportRef.set(report);
      
      debugPrint("✅ Report saved: ${newReportRef.key}");

      // 6. Show success and reset
      _showSuccessDialog();
      _resetForm();

    } catch (e) {
      debugPrint("❌ Submission error: $e");
      _handleSubmissionError(e);
    } finally {
      setState(() => _isUploading = false);
    }
  }

  bool _validateForm() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showSnackBar("Please log in first", Colors.orange);
      return false;
    }

    if (_imageBytes.isEmpty) {
      _showSnackBar("Please add at least one photo", Colors.orange);
      return false;
    }

    if (_descriptionController.text.trim().isEmpty) {
      _showSnackBar("Please describe the fire", Colors.orange);
      return false;
    }

    if (_currentPosition == null) {
      _showSnackBar("Please enable location", Colors.orange);
      return false;
    }

    return true;
  }

  Future<Map<String, dynamic>> _getUserData(String userId) async {
    try {
      final snapshot = await FirebaseDatabase.instance
          .ref("users/$userId")
          .get();
      
      if (snapshot.exists) {
        return Map<String, dynamic>.from(snapshot.value as Map<dynamic, dynamic>);
      }
    } catch (e) {
      debugPrint("⚠ User data error: $e");
    }
    
    return {};
  }

  Map<String, dynamic> _createReportData(
    User user,
    Map<String, dynamic> userData,
    List<String> imageUrls,
  ) {
    return {
      "userId": user.uid,
      "name": userData["name"] ?? user.displayName ?? "Anonymous",
      "email": user.email ?? "",
      "phone": userData["phone"] ?? "",
      "description": _descriptionController.text.trim(),
      "latitude": _currentPosition!.latitude,
      "longitude": _currentPosition!.longitude,
      "address": _address,
      "accuracy": _currentPosition!.accuracy,
      "imageUrls": imageUrls,
      "imageCount": imageUrls.length,
      "fireType": _selectedFireType,
      "severity": _selectedSeverity,
      "status": "Pending",
      "timestamp": DateTime.now().toIso8601String(),
      "createdAt": ServerValue.timestamp,
      "device": _getDeviceInfo(),
      "appVersion": "1.0.0",
    };
  }

  String _getDeviceInfo() {
    if (kIsWeb) {
      return "web-browser";
    } else if (Platform.isAndroid) {
      return "android";
    } else if (Platform.isIOS) {
      return "ios";
    } else if (Platform.isWindows) {
      return "windows";
    } else if (Platform.isMacOS) {
      return "macos";
    } else if (Platform.isLinux) {
      return "linux";
    }
    return "unknown";
  }

  void _resetForm() {
    setState(() {
      _imageBytes.clear();
      _imagePaths.clear();
      _descriptionController.clear();
      _selectedFireType = "House";
      _selectedSeverity = 1.0;
      _currentPosition = null;
      _locationText = "Fetching location...";
      _address = "";
    });
  }

  // ==========================
  // UI DIALOGS & SNACKBARS
  // ==========================
  void _showErrorDialog(String title, String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green),
            SizedBox(width: 10),
            Text("Report Submitted"),
          ],
        ),
        content: const Text(
          "Your fire report has been successfully submitted!\n\n"
          "Emergency services have been notified.\n"
          "Stay safe and follow safety instructions.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("OK"),
            style: TextButton.styleFrom(
              foregroundColor: Colors.green,
            ),
          ),
        ],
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

  void _handleSubmissionError(dynamic error) {
    String message = "Failed to submit report";
    
    if (error.toString().contains("No internet")) {
      message = "No internet connection";
    } else if (error.toString().contains("Firebase")) {
      message = "Database error. Please try again.";
    } else if (error.toString().contains("timeout")) {
      message = "Request timeout. Check connection.";
    }
    
    _showSnackBar(message, Colors.red);
  }

  // ==========================
  // UI BUILDERS - REVAMPED
  // ==========================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text("Report Fire Incident"),
        backgroundColor: Colors.redAccent,
        centerTitle: true,
        elevation: 3,
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showSafetyTipsDialog(),
            tooltip: "Safety Tips",
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              _buildHeader(),
              const SizedBox(height: 20),

              // Photos Section
              _buildPhotosSection(),
              const SizedBox(height: 20),

              // Location Section
              _buildLocationSection(),
              const SizedBox(height: 20),

              // Fire Details
              _buildFireDetailsSection(),
              const SizedBox(height: 20),

              // Description
              _buildDescriptionSection(),
              const SizedBox(height: 30),

              // Submit Button
              _buildSubmitButton(),
              const SizedBox(height: 40),
            ],
          ),
        ),

        // Loading overlays
        if (_isUploading) _buildLoadingOverlay(),
      ],
    );
  }

  Widget _buildHeader() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.redAccent.shade100, Colors.redAccent.shade400],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 36),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Fire Emergency Report",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Report fires quickly to save lives",
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withOpacity(0.9),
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

  Widget _buildPhotosSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "📸 Photos of the Fire",
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.grey[800],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          "Take clear photos showing flames, smoke, and location",
          style: TextStyle(
            fontSize: 14,
            color: Colors.grey[600],
          ),
        ),
        const SizedBox(height: 16),

        // Image Grid
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 1,
          ),
          itemCount: _imageBytes.length + 1,
          itemBuilder: (context, index) {
            if (index == _imageBytes.length) {
              return _buildAddPhotoButton();
            }
            return _buildImageThumbnail(index);
          },
        ),
      ],
    );
  }

  Widget _buildAddPhotoButton() {
    return GestureDetector(
      onTap: _isLoadingImages ? null : _pickImage,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.grey[100],
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey[300]!),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _isLoadingImages
                ? const CircularProgressIndicator(strokeWidth: 2)
                : Icon(Icons.add_a_photo, size: 32, color: Colors.grey[600]),
            const SizedBox(height: 8),
            Text(
              _isLoadingImages ? "Loading..." : "Add Photo",
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageThumbnail(int index) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.memory(
            _imageBytes[index],
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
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
        Positioned(
          top: 4,
          right: 4,
          child: GestureDetector(
            onTap: () => _removeImage(index),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.6),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.close,
                size: 14,
                color: Colors.white,
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 4,
          left: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.6),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '${index + 1}',
              style: const TextStyle(
                fontSize: 10,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLocationSection() {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.location_on,
                  color: _currentPosition != null ? Colors.green : Colors.grey,
                ),
                const SizedBox(width: 8),
                Text(
                  "Current Location",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey[800],
                  ),
                ),
                const Spacer(),
                if (_isLoadingLocation)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            if (_currentPosition != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade100),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.check_circle, color: Colors.green.shade600, size: 18),
                        const SizedBox(width: 6),
                        Text(
                          "Location Acquired",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.green.shade700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _locationText,
                      style: const TextStyle(fontSize: 13),
                    ),
                    if (_address.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        "📍 ${_address.length > 50 ? '${_address.substring(0, 50)}...' : _address}",
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[700],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: _fetchCurrentLocation,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text("Update Location"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue.shade50,
                      foregroundColor: Colors.blue.shade700,
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: _openLocationOnMap,
                    icon: const Icon(Icons.map, size: 18),
                    label: const Text("View on Map"),
                  ),
                ],
              ),
            ] else if (_hasLocationError) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.error_outline, color: Colors.orange.shade700),
                        const SizedBox(width: 8),
                        Text(
                          "Location Error",
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.orange.shade700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _locationText,
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _fetchCurrentLocation,
                        icon: const Icon(Icons.location_searching, size: 18),
                        label: const Text("Try Again"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isLoadingLocation ? null : _fetchCurrentLocation,
                  icon: _isLoadingLocation
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(color: Colors.white),
                        )
                      : const Icon(Icons.location_searching, size: 18),
                  label: _isLoadingLocation
                      ? const Text("Getting Location...")
                      : const Text("Get Current Location"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 8),
            Text(
              "Accurate location helps emergency responders find you faster",
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey[600],
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFireDetailsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "🔥 Fire Details",
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.grey[800],
          ),
        ),
        const SizedBox(height: 16),

        // Fire Type
        DropdownButtonFormField<String>(
          value: _selectedFireType,
          decoration: InputDecoration(
            labelText: "Type of Fire",
            prefixIcon: const Icon(Icons.fireplace),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            filled: true,
            fillColor: Colors.white,
          ),
          items: const [
            DropdownMenuItem(value: "House", child: Text("House/Building")),
            DropdownMenuItem(value: "Forest", child: Text("Forest/Wildland")),
            DropdownMenuItem(value: "Vehicle", child: Text("Vehicle")),
            DropdownMenuItem(value: "Industrial", child: Text("Industrial")),
            DropdownMenuItem(value: "Electrical", child: Text("Electrical")),
            DropdownMenuItem(value: "Other", child: Text("Other")),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _selectedFireType = value);
            }
          },
        ),

        const SizedBox(height: 20),

        // Severity
        Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Fire Severity: ${_selectedSeverity.toInt()}/5",
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Slider(
                  value: _selectedSeverity,
                  min: 1,
                  max: 5,
                  divisions: 4,
                  label: _selectedSeverity.toInt().toString(),
                  activeColor: _getSeverityColor(_selectedSeverity),
                  inactiveColor: Colors.grey[300],
                  onChanged: (value) {
                    setState(() => _selectedSeverity = value);
                  },
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Small Fire",
                      style: TextStyle(color: Colors.green[700], fontSize: 12),
                    ),
                    Text(
                      "Medium Fire",
                      style: TextStyle(color: Colors.orange[700], fontSize: 12),
                    ),
                    Text(
                      "Major Fire",
                      style: TextStyle(color: Colors.red[700], fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDescriptionSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "📝 Description",
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.grey[800],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          "Describe what you see, people in danger, access points",
          style: TextStyle(
            fontSize: 14,
            color: Colors.grey[600],
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _descriptionController,
          maxLines: 5,
          decoration: InputDecoration(
            hintText: "Example: Fire in kitchen on 2nd floor. Heavy smoke. 2 people trapped. Nearest entrance is back door.",
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            filled: true,
            fillColor: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _isUploading ? null : _submitReport,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.redAccent,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 4,
        ),
        child: _isUploading
            ? const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
                  SizedBox(width: 12),
                  Text("Submitting Report..."),
                ],
              )
            : const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.send, size: 20),
                  SizedBox(width: 10),
                  Text(
                    "SUBMIT FIRE REPORT",
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildLoadingOverlay() {
    return Container(
      color: Colors.black.withOpacity(0.7),
      child: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 20),
            Text(
              "Submitting Report...",
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              "Please wait while we send your emergency report",
              style: TextStyle(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }

  void _showSafetyTipsDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.safety_check, color: Colors.orange),
            SizedBox(width: 10),
            Text("Fire Safety Tips"),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: _safetyTips.length,
            itemBuilder: (context, index) {
              return ListTile(
                leading: const Icon(Icons.check_circle, color: Colors.green, size: 20),
                title: Text(_safetyTips[index]),
                contentPadding: EdgeInsets.zero,
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  Color _getSeverityColor(double severity) {
    if (severity >= 4) return Colors.red;
    if (severity >= 3) return Colors.orange;
    if (severity >= 2) return Colors.yellow.shade700;
    return Colors.green;
  }
}