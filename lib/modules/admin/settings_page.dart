// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final User? _user = FirebaseAuth.instance.currentUser;
  bool _isLoading = false;
  bool _notificationsEnabled = true;
  // ignore: unused_field
  bool _darkMode = false;
  bool _autoSaveEnabled = true;
  String _selectedLanguage = 'English';
  String _selectedTheme = 'System Default';
  String _dataExportFormat = 'PDF';

  final List<String> _languages = [
    'English',
    'Spanish',
    'French',
    'German',
    'Japanese',
    'Chinese'
  ];

  final List<String> _themes = [
    'System Default',
    'Light',
    'Dark',
    'Red Alert',
    'Blue'
  ];

  final List<String> _exportFormats = [
    'PDF',
    'CSV',
    'Excel',
    'JSON'
  ];

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
        _darkMode = prefs.getBool('dark_mode') ?? false;
        _autoSaveEnabled = prefs.getBool('auto_save_enabled') ?? true;
        _selectedLanguage = prefs.getString('selected_language') ?? 'English';
        _selectedTheme = prefs.getString('selected_theme') ?? 'System Default';
        _dataExportFormat = prefs.getString('data_export_format') ?? 'PDF';
      });
    } catch (e) {
      debugPrint('Error loading settings: $e');
    }
  }

  Future<void> _saveSetting(String key, dynamic value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value is bool) {
        await prefs.setBool(key, value);
      } else if (value is String) {
        await prefs.setString(key, value);
      }
    } catch (e) {
      debugPrint('Error saving setting: $e');
    }
  }

  Future<void> _resetToDefaults() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset Settings'),
        content: const Text('Are you sure you want to reset all settings to default values?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
            ),
            child: const Text('Reset', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() {
        _isLoading = true;
      });

      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.clear();
        
        await _loadSettings();
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Settings reset to defaults'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      } finally {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _exportSettings() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final allSettings = prefs.getKeys().map((key) {
        final value = prefs.get(key);
        return '$key: $value';
      }).join('\n');

      await Clipboard.setData(ClipboardData(text: allSettings));
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Settings copied to clipboard'),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Export failed: ${e.toString()}'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _clearCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear Cache'),
        content: const Text('This will clear all cached data. This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orangeAccent,
            ),
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() {
        _isLoading = true;
      });

      // Simulate cache clearing
      await Future.delayed(const Duration(seconds: 1));
      
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Cache cleared successfully'),
          backgroundColor: Colors.green,
          duration: const Duration(seconds: 2),
        ),
      );
      
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _checkForUpdates() async {
    setState(() {
      _isLoading = true;
    });

    // Simulate update check
    await Future.delayed(const Duration(seconds: 2));
    
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('You are using the latest version'),
        backgroundColor: Colors.green,
        duration: Duration(seconds: 2),
      ),
    );
    
    setState(() {
      _isLoading = false;
    });
  }

  Future<void> _showAppInfo() async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('App Information'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Fire Response Admin',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text('Version: 2.1.0'),
            const SizedBox(height: 5),
            const Text('Build: 2024.12.01'),
            const SizedBox(height: 5),
            const Text('Firebase: Connected'),
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 10),
            const Text(
              'Developed by Fire Response Team',
              style: TextStyle(fontStyle: FontStyle.italic),
            ),
            const SizedBox(height: 10),
            Text(
              'User: ${_user?.email ?? 'Unknown'}',
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingSection({
    required String title,
    required Widget child,
    IconData? icon,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, color: Colors.redAccent, size: 20),
                  const SizedBox(width: 8),
                ],
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }

  Widget _buildToggleSetting({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      title: Text(title),
      subtitle: Text(subtitle),
      value: value,
      onChanged: (bool newValue) {
        onChanged(newValue);
        _saveSetting(
          title.toLowerCase().replaceAll(' ', '_'),
          newValue,
        );
      },
      activeThumbColor: Colors.redAccent,
    );
  }

  Widget _buildDropdownSetting({
    required String title,
    required String subtitle,
    required String value,
    required List<String> options,
    required ValueChanged<String> onChanged,
  }) {
    return ListTile(
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: DropdownButton<String>(
        value: value,
        onChanged: (String? newValue) {
          if (newValue != null) {
            onChanged(newValue);
            _saveSetting(
              title.toLowerCase().replaceAll(' ', '_'),
              newValue,
            );
          }
        },
        items: options.map<DropdownMenuItem<String>>((String value) {
          return DropdownMenuItem<String>(
            value: value,
            child: Text(value),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildActionButton({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color),
      ),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: Colors.redAccent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(color: Colors.white),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.redAccent))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // User Info Card
                Card(
                  elevation: 3,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 30,
                          backgroundColor: Colors.redAccent,
                          child: Icon(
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
                              const Text(
                                'Administrator',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _user?.email ?? 'Unknown User',
                                style: const TextStyle(color: Colors.grey),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'UID: ${_user?.uid.substring(0, 8)}...',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                
                const SizedBox(height: 20),
                
                // General Settings
                _buildSettingSection(
                  title: 'General Settings',
                  icon: Icons.settings,
                  child: Column(
                    children: [
                      _buildToggleSetting(
                        title: 'Push Notifications',
                        subtitle: 'Receive alerts and updates',
                        value: _notificationsEnabled,
                        onChanged: (value) {
                          setState(() {
                            _notificationsEnabled = value;
                          });
                        },
                      ),
                      _buildToggleSetting(
                        title: 'Auto Save',
                        subtitle: 'Automatically save changes',
                        value: _autoSaveEnabled,
                        onChanged: (value) {
                          setState(() {
                            _autoSaveEnabled = value;
                          });
                        },
                      ),
                      _buildDropdownSetting(
                        title: 'Language',
                        subtitle: 'Select app language',
                        value: _selectedLanguage,
                        options: _languages,
                        onChanged: (value) {
                          setState(() {
                            _selectedLanguage = value;
                          });
                        },
                      ),
                      _buildDropdownSetting(
                        title: 'Theme',
                        subtitle: 'Choose app theme',
                        value: _selectedTheme,
                        options: _themes,
                        onChanged: (value) {
                          setState(() {
                            _selectedTheme = value;
                          });
                        },
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 16),
                
                // Data Settings
                _buildSettingSection(
                  title: 'Data Management',
                  icon: Icons.data_usage,
                  child: Column(
                    children: [
                      _buildDropdownSetting(
                        title: 'Export Format',
                        subtitle: 'Default format for data export',
                        value: _dataExportFormat,
                        options: _exportFormats,
                        onChanged: (value) {
                          setState(() {
                            _dataExportFormat = value;
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      _buildActionButton(
                        title: 'Export Settings',
                        subtitle: 'Copy current settings to clipboard',
                        icon: Icons.content_copy,
                        color: Colors.blue,
                        onTap: _exportSettings,
                      ),
                      _buildActionButton(
                        title: 'Clear Cache',
                        subtitle: 'Remove temporary files and data',
                        icon: Icons.delete_sweep,
                        color: Colors.orange,
                        onTap: _clearCache,
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 16),
                
                // App Settings
                _buildSettingSection(
                  title: 'Application',
                  icon: Icons.apps,
                  child: Column(
                    children: [
                      _buildActionButton(
                        title: 'Check for Updates',
                        subtitle: 'Check for latest app version',
                        icon: Icons.update,
                        color: Colors.green,
                        onTap: _checkForUpdates,
                      ),
                      _buildActionButton(
                        title: 'App Information',
                        subtitle: 'Version, build, and app details',
                        icon: Icons.info,
                        color: Colors.purple,
                        onTap: _showAppInfo,
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 16),
                
                // Reset Section
                _buildSettingSection(
                  title: 'Advanced',
                  icon: Icons.warning,
                  child: Column(
                    children: [
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.redAccent.withOpacity(0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.restore,
                            color: Colors.redAccent,
                          ),
                        ),
                        title: const Text('Reset to Defaults'),
                        subtitle: const Text('Restore all settings to factory default'),
                        trailing: ElevatedButton(
                          onPressed: _resetToDefaults,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.redAccent,
                          ),
                          child: const Text(
                            'Reset',
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Note: This will reset all your preferences including notifications, theme, and language settings.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 30),
                
                // Version Info
                Center(
                  child: Column(
                    children: [
                      const Text(
                        'Fire Response Admin',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Version 2.1.0 • Build 2024.12.01',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'User: ${_user?.email ?? 'Unknown'}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 40),
              ],
            ),
    );
  }
}