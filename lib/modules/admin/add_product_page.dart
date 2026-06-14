// ignore_for_file: unnecessary_import, deprecated_member_use

import 'dart:async'; // For TimeoutException
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io'; // For Platform, File, HttpException

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart'; // Add for mobile permissions

class AddProductPage extends StatefulWidget {
  const AddProductPage({super.key});

  @override
  State<AddProductPage> createState() => _AddProductPageState();
}

class _AddProductPageState extends State<AddProductPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _stockController = TextEditingController();
  String? _selectedCategory;
  XFile? _imageFile;
  String? _uploadedImageUrl;
  bool _isLoading = false;
  String? _editingProductKey;
  String? _userRole;
  bool _isUploadingImage = false;

  final _picker = ImagePicker();
  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref("products");
  final DatabaseReference _usersRef = FirebaseDatabase.instance.ref("users");
  final List<String> _categories = [
    'Fire Extinguishers',
    'Safety Equipment',
    'Alarms & Detectors',
    'First Aid',
    'Emergency Kits',
    'Protective Gear',
    'Other'
  ];

  // ---------------------- Cloudinary config ----------------------
  static const String cloudName = "db71hipuo";
  static const String uploadPreset = "flutter_upload";

  @override
  void initState() {
    super.initState();
    _fetchUserRole();
  }

  Future<void> _fetchUserRole() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      try {
        final snapshot = await _usersRef.child(uid).get();
        if (snapshot.exists) {
          final userData = snapshot.value as Map<dynamic, dynamic>;
          setState(() {
            _userRole = (userData['role'] ?? 'user').toString();
          });
        }
      } catch (e) {
        debugPrint('Error fetching user role: $e');
      }
    }
  }

  // ---------------------- Pick image with permission handling ----------------------
  Future<void> _pickImage() async {
    try {
      // Handle permissions for mobile platforms
      if (!kIsWeb) {
        debugPrint('📱 Mobile platform detected - checking permissions');
        
        PermissionStatus status;
        if (Platform.isAndroid) {
          // For Android 13+ (API 33+), use photos permission[citation:1]
          if (Platform.version.contains('33') || Platform.version.contains('34')) {
            status = await Permission.photos.request();
          } else {
            // For older Android versions
            status = await Permission.storage.request();
          }
        } else if (Platform.isIOS) {
          // For iOS, use photos permission[citation:1]
          status = await Permission.photos.request();
        } else {
          status = await Permission.storage.request();
        }
        
        if (status != PermissionStatus.granted) {
          _showSnackBar('❌ Permission denied to access photos');
          debugPrint('Permission status: $status');
          return;
        }
      }
      
      final pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      
      if (pickedFile != null) {
        debugPrint('📱 Selected file path: ${pickedFile.path}');
        setState(() {
          _imageFile = pickedFile;
          _uploadedImageUrl = null;
        });
        
        await _uploadImage();
      }
    } on PlatformException catch (e) {
      debugPrint('🚨 Platform exception: $e');
      _showSnackBar('❌ Platform error: ${e.message}');
    } catch (e) {
      _showSnackBar('❌ Failed to pick image: ${e.toString().split(':').first}');
      debugPrint('Image pick error: $e');
    }
  }

  // ---------------------- Upload image to Cloudinary ----------------------
  Future<void> _uploadImage() async {
    if (_imageFile == null) return;
    
    setState(() => _isUploadingImage = true);
    
    try {
      final url = Uri.parse("https://api.cloudinary.com/v1_1/$cloudName/image/upload");
      debugPrint('🔄 Starting upload to Cloudinary...');
      
      http.MultipartRequest req;
      
      if (kIsWeb) {
        // Web version
        final bytes = await _imageFile!.readAsBytes();
        debugPrint('🌐 Web: ${bytes.length} bytes');
        req = http.MultipartRequest("POST", url)
          ..fields["upload_preset"] = uploadPreset
          ..files.add(http.MultipartFile.fromBytes(
            "file",
            bytes,
            filename: "product_${DateTime.now().millisecondsSinceEpoch}.jpg",
          ));
      } else {
        // Mobile version - check if file exists
        final file = File(_imageFile!.path);
        if (!await file.exists()) {
          debugPrint('❌ File does not exist: ${_imageFile!.path}');
          throw Exception('File does not exist: ${_imageFile!.path}');
        }
        
        debugPrint('📱 Mobile: Uploading from ${_imageFile!.path}');
        debugPrint('📱 File size: ${await file.length()} bytes');
        
        req = http.MultipartRequest("POST", url)
          ..fields["upload_preset"] = uploadPreset
          ..files.add(await http.MultipartFile.fromPath(
            "file", 
            _imageFile!.path,
            filename: "product_${DateTime.now().millisecondsSinceEpoch}.jpg",
          ));
      }
      
      // Add timeout and better error handling[citation:2]
      final streamedResponse = await req.send().timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          throw TimeoutException('Cloudinary upload timed out after 30 seconds');
        },
      );
      
      final response = await http.Response.fromStream(streamedResponse);
      debugPrint('📡 Upload response status: ${response.statusCode}');
      
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);
        if (data["secure_url"] != null) {
          setState(() {
            _uploadedImageUrl = data["secure_url"];
          });
          _showSnackBar('✅ Image uploaded successfully');
          debugPrint('✅ Cloudinary URL: ${data["secure_url"]}');
        } else {
          debugPrint('❌ No secure_url in response: ${response.body}');
          throw Exception('No secure_url in response: ${response.body}');
        }
      } else {
        debugPrint('❌ Upload failed with status ${response.statusCode}: ${response.body}');
        throw Exception('Upload failed with status: ${response.statusCode}');
      }
    } on TimeoutException catch (e) {
      debugPrint('⏱️ Upload timeout: $e');
      _showSnackBar('❌ Upload timed out. Check your internet connection.');
    } on SocketException catch (e) {
      debugPrint('📡 Network error: $e');
      _showSnackBar('❌ Network error. Please check your connection.');
    } on HttpException catch (e) {
      debugPrint('🌐 HTTP error: $e');
      _showSnackBar('❌ Server error during upload.');
    } catch (e) {
      debugPrint('❌ Upload error: $e');
      _showSnackBar('❌ Upload failed: ${e.toString().split(':').first}');
      setState(() {
        _uploadedImageUrl = null;
      });
    } finally {
      setState(() => _isUploadingImage = false);
    }
  }

  // ---------------------- Save product ----------------------
  Future<void> _saveProduct() async {
    if (_userRole != 'admin') {
      _showSnackBar('❌ Only admins can add/edit products');
      return;
    }

    if (!_formKey.currentState!.validate()) return;
    
    if (_editingProductKey == null && _uploadedImageUrl == null) {
      _showSnackBar('❌ Please upload a product image');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final productData = {
        'name': _nameController.text.trim(),
        'price': double.parse(_priceController.text.trim()),
        'description': _descriptionController.text.trim(),
        'category': _selectedCategory ?? 'Other',
        'stock': int.parse(_stockController.text.trim()),
        'imageUrl': _uploadedImageUrl ?? '',
        'timestamp': ServerValue.timestamp,
        'updatedAt': ServerValue.timestamp,
      };

      if (_editingProductKey != null) {
        await _dbRef.child(_editingProductKey!).update(productData);
        _showSnackBar('✅ Product updated successfully');
      } else {
        await _dbRef.push().set(productData);
        _showSnackBar('✅ Product added successfully');
      }

      _clearForm();
    } catch (e) {
      _showSnackBar('❌ Error saving product: $e');
      debugPrint('Save product error: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _clearForm() {
    _formKey.currentState?.reset();
    _nameController.clear();
    _priceController.clear();
    _descriptionController.clear();
    _stockController.clear();
    setState(() {
      _imageFile = null;
      _uploadedImageUrl = null;
      _selectedCategory = null;
      _editingProductKey = null;
      _isUploadingImage = false;
    });
  }

  void _editProduct(Map<String, dynamic> product) {
    setState(() {
      _editingProductKey = product['key'];
      _nameController.text = product['name'] ?? '';
      _priceController.text = (product['price'] ?? '').toString();
      _descriptionController.text = product['description'] ?? '';
      _stockController.text = (product['stock'] ?? '0').toString();
      _selectedCategory = product['category'] ?? 'Other';
      _uploadedImageUrl = product['imageUrl'];
      _imageFile = null;
    });
  }

  Future<void> _deleteProduct(String key) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Confirm Delete"),
        content: const Text("Are you sure you want to delete this product? This action cannot be undone."),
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

    if (confirmed == true) {
      try {
        await _dbRef.child(key).remove();
        _showSnackBar('✅ Product deleted');
      } catch (e) {
        _showSnackBar('❌ Error deleting product: $e');
      }
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ---------------------- Display image preview ----------------------
  Widget _getImagePreview() {
    if (_isUploadingImage) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Colors.redAccent),
            SizedBox(height: 10),
            Text('Uploading...'),
          ],
        ),
      );
    }
    
    if (_uploadedImageUrl != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.network(
              _uploadedImageUrl!,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => const Center(
                child: Icon(Icons.broken_image, size: 50, color: Colors.grey),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: CircleAvatar(
              backgroundColor: Colors.black54,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 20),
                onPressed: () => setState(() {
                  _uploadedImageUrl = null;
                  _imageFile = null;
                }),
              ),
            ),
          ),
        ],
      );
    }
    
    if (_imageFile != null) {
      return FutureBuilder<Uint8List>(
        future: _imageFile!.readAsBytes(),
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    snapshot.data!,
                    fit: BoxFit.cover,
                  ),
                ),
                Positioned(
                  bottom: 8,
                  right: 8,
                  child: ElevatedButton.icon(
                    onPressed: _uploadImage,
                    icon: const Icon(Icons.cloud_upload),
                    label: const Text('Upload'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                    ),
                  ),
                ),
              ],
            );
          }
          return const Center(child: CircularProgressIndicator());
        },
      );
    }
    
    return const Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.camera_alt, size: 50, color: Colors.grey),
        SizedBox(height: 10),
        Text('Tap to select image'),
        SizedBox(height: 5),
        Text(
          'Recommended: 1200x1200, JPG/PNG',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ],
    );
  }

  // ---------------------- UI ----------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_editingProductKey != null ? "Edit Product" : "Add Product"),
        backgroundColor: Colors.redAccent,
        actions: _editingProductKey != null
            ? [
                IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: _clearForm,
                  tooltip: 'Cancel Edit',
                ),
              ]
            : null,
      ),
      body: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              child: Column(
                children: [
                  Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        _buildTextField(_nameController, "Product Name"),
                        const SizedBox(height: 15),
                        Row(
                          children: [
                            Expanded(
                              child: _buildTextField(
                                _priceController,
                                "Price (₦)",
                                keyboard: TextInputType.number,
                                validator: (v) {
                                  if (v == null || v.isEmpty) return "Enter product price";
                                  final price = double.tryParse(v);
                                  if (price == null || price <= 0) return "Enter a valid price";
                                  return null;
                                },
                              ),
                            ),
                            const SizedBox(width: 15),
                            Expanded(
                              child: _buildTextField(
                                _stockController,
                                "Stock",
                                keyboard: TextInputType.number,
                                validator: (v) {
                                  if (v == null || v.isEmpty) return "Enter stock amount";
                                  final stock = int.tryParse(v);
                                  if (stock == null || stock < 0) return "Enter valid stock";
                                  return null;
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 15),
                        _buildCategoryDropdown(),
                        const SizedBox(height: 15),
                        _buildTextField(
                          _descriptionController, 
                          "Description", 
                          maxLines: 3,
                          validator: (v) {
                            if (v == null || v.isEmpty) return "Enter product description";
                            if (v.length < 10) return "Description too short (min 10 chars)";
                            return null;
                          },
                        ),
                        const SizedBox(height: 20),
                        _buildImagePicker(),
                        const SizedBox(height: 30),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _saveProduct,
                            icon: const Icon(Icons.save),
                            label: Text(_editingProductKey != null ? "Update Product" : "Save Product"),
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              backgroundColor: Colors.redAccent,
                            ),
                          ),
                        ),
                        if (_editingProductKey != null)
                          const SizedBox(height: 10),
                        if (_editingProductKey != null)
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton(
                              onPressed: _clearForm,
                              child: const Text("Cancel Edit"),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 40),
                  const Divider(),
                  const SizedBox(height: 20),
                  _buildProductList(),
                ],
              ),
            ),
          ),
          if (_isLoading)
            Container(
              color: Colors.black.withOpacity(0.5),
              child: const Center(
                child: CircularProgressIndicator(color: Colors.redAccent),
              ),
            ),
        ],
      ),
    );
  }

  // ... Rest of your helper methods (_buildTextField, _buildCategoryDropdown, 
  // _buildImagePicker, _buildProductList, _getStockColor) remain the same as before
  // (they were correct in your original code)
  
  Widget _buildTextField(
    TextEditingController controller,
    String label, {
    TextInputType keyboard = TextInputType.text,
    String? Function(String?)? validator,
    int maxLines = 1,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboard,
      maxLines: maxLines,
      validator: validator ?? (v) => v == null || v.isEmpty ? "Enter $label" : null,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 15),
      ),
    );
  }

  Widget _buildCategoryDropdown() {
    return DropdownButtonFormField<String>(
      value: _selectedCategory,
      items: _categories
          .map((cat) => DropdownMenuItem(
                value: cat,
                child: Text(cat),
              ))
          .toList(),
      onChanged: (val) => setState(() => _selectedCategory = val),
      decoration: InputDecoration(
        labelText: "Category",
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 15),
      ),
      validator: (v) => v == null || v.isEmpty ? "Select category" : null,
      hint: const Text("Select a category"),
    );
  }

  Widget _buildImagePicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Product Image',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: _pickImage,
          child: Container(
            height: 200,
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border.all(
                color: _imageFile != null || _uploadedImageUrl != null
                    ? Colors.green
                    : Colors.grey,
                width: 2,
              ),
              borderRadius: BorderRadius.circular(12),
              color: Colors.grey[50],
            ),
            child: _getImagePreview(),
          ),
        ),
        if (_uploadedImageUrl == null && _editingProductKey == null)
          Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: Text(
              'Image is required',
              style: TextStyle(color: Colors.red[700], fontSize: 12),
            ),
          ),
      ],
    );
  }

  Widget _buildProductList() {
    return StreamBuilder<DatabaseEvent>(
      stream: _dbRef.onValue,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: Colors.redAccent));
        }

        if (!snapshot.hasData || snapshot.data?.snapshot.value == null) {
          return const Center(
            child: Column(
              children: [
                Icon(Icons.inventory, size: 50, color: Colors.grey),
                SizedBox(height: 10),
                Text('No products yet'),
              ],
            ),
          );
        }

        try {
          final data = snapshot.data!;
          final value = data.snapshot.value;

          if (value == null) {
            return const Center(child: Text('No products found'));
          }

          final Map<dynamic, dynamic> productsMap = value as Map<dynamic, dynamic>;
          final products = <Map<String, dynamic>>[];

          productsMap.forEach((key, value) {
            if (value != null) {
              final product = Map<String, dynamic>.from(value as Map<dynamic, dynamic>);
              product['key'] = key.toString();
              products.add(product);
            }
          });

          if (products.isEmpty) {
            return const Center(child: Text('No products found'));
          }

          products.sort((a, b) {
            final aTime = a['timestamp'] ?? 0;
            final bTime = b['timestamp'] ?? 0;
            return bTime.compareTo(aTime);
          });

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Existing Products',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  Text(
                    'Total: ${products.length}',
                    style: const TextStyle(color: Colors.grey),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: products.length,
                itemBuilder: (context, index) {
                  final product = products[index];
                  // ignore: unused_local_variable
                  final stock = product['stock'] ?? 0;
                  
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: (product['imageUrl'] ?? '').isNotEmpty
                          ? Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                image: DecorationImage(
                                  image: NetworkImage(product['imageUrl']),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            )
                          : Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                color: Colors.grey[200],
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.image, color: Colors.grey),
                            ),
                      title: Text(
                        product['name'] ?? 'Unnamed Product',
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                '₦${product['price'] ?? '0'}',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: _getStockColor(product['stock'] ?? 0),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'Stock: ${product['stock'] ?? 0}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            product['category'] ?? 'No category',
                            style: const TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                      trailing: _userRole == 'admin'
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit, color: Colors.blue),
                                  onPressed: () => _editProduct(product),
                                  tooltip: 'Edit Product',
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete, color: Colors.red),
                                  onPressed: () => _deleteProduct(product['key']),
                                  tooltip: 'Delete Product',
                                ),
                              ],
                            )
                          : null,
                      onTap: () => _editProduct(product),
                    ),
                  );
                },
              ),
            ],
          );
        } catch (e) {
          debugPrint('Error parsing products: $e');
          return Center(
            child: Text('Error loading products: $e'),
          );
        }
      },
    );
  }

  Color _getStockColor(int stock) {
    if (stock == 0) return Colors.red;
    if (stock <= 10) return Colors.orange;
    return Colors.green;
  }
}