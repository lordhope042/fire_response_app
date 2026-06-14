import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

class SafetyTipsPage extends StatefulWidget {
  const SafetyTipsPage({super.key});

  @override
  State<SafetyTipsPage> createState() => _SafetyTipsPageState();
}

class _SafetyTipsPageState extends State<SafetyTipsPage> {
  final DatabaseReference _tipsRef =
      FirebaseDatabase.instance.ref("safety_tips");
  final TextEditingController _tipController = TextEditingController();
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Manage Safety Tips"),
        backgroundColor: Colors.redAccent,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: "Add New Tip",
            onPressed: () => _showTipDialog(),
          ),
        ],
      ),
      body: StreamBuilder(
        stream: _tipsRef.onValue,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting || _loading) {
            return const Center(
                child: CircularProgressIndicator(color: Colors.redAccent));
          }

          if (snapshot.hasError) {
            return const Center(child: Text("❌ Error loading safety tips"));
          }

          if (!snapshot.hasData || snapshot.data?.snapshot.value == null) {
            return const Center(child: Text("No safety tips available"));
          }

          final tipsData = Map<String, dynamic>.from(
            snapshot.data!.snapshot.value as Map,
          );

          final tipsList = tipsData.entries
              .map((e) => {'id': e.key, 'text': e.value.toString()})
              .toList();

          return ListView.builder(
            padding: const EdgeInsets.all(10),
            itemCount: tipsList.length,
            itemBuilder: (context, index) {
              final tip = tipsList[index];
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 6),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                elevation: 3,
                child: ListTile(
                  leading: const Icon(Icons.lightbulb_outline,
                      color: Colors.redAccent),
                  title: Text(tip['text'] ?? ''),
                  trailing: PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert),
                    onSelected: (value) {
                      if (value == "Edit") {
                        _showTipDialog(id: tip['id'], oldText: tip['text']);
                      } else if (value == "Delete") {
                        _deleteTip(tip['id']!);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: "Edit", child: Text("Edit Tip")),
                      PopupMenuItem(
                        value: "Delete",
                        child: Text("Delete",
                            style: TextStyle(color: Colors.red)),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// Reusable dialog for adding/editing a tip
  Future<void> _showTipDialog({String? id, String? oldText}) async {
    _tipController.text = oldText ?? '';

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(id == null ? "Add Safety Tip" : "Edit Safety Tip"),
        content: TextField(
          controller: _tipController,
          decoration: const InputDecoration(
            labelText: "Enter tip...",
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () async {
              final text = _tipController.text.trim();
              if (text.isEmpty) return;

              Navigator.pop(context);

              if (id == null) {
                await _addTip(text);
              } else {
                await _updateTip(id, text);
              }
            },
            child: Text(id == null ? "Add" : "Save"),
          ),
        ],
      ),
    );
  }

  Future<void> _addTip(String text) async {
    setState(() => _loading = true);
    await _tipsRef.push().set(text);
    setState(() => _loading = false);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("✅ Safety tip added successfully")),
    );
  }

  Future<void> _updateTip(String id, String newText) async {
    await _tipsRef.child(id).set(newText);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("✏️ Tip updated successfully")),
    );
  }

  Future<void> _deleteTip(String id) async {
    await _tipsRef.child(id).remove();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("🗑️ Tip deleted")),
    );
  }
}
