import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

import 'report_page.dart';
import 'track_page.dart';
import 'report_history_page.dart'; // Changed from shop_page.dart
import 'profile_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _currentIndex = 0;
  String userName = "Loading...";

  final _auth = FirebaseAuth.instance;
  final _db = FirebaseDatabase.instance.ref();

  @override
  void initState() {
    super.initState();
    _fetchUserName();
  }

  /// Dynamic pages using getter ensures UI always gets updated username
  List<Widget> get _pages => [
        DashboardPage(
          userName: userName,
          jumpToPage: (index) {
            setState(() => _currentIndex = index);
          },
        ),
        const ReportPage(),
        const TrackPage(),
        const ReportHistoryPage(), // Changed from ShopPage()
        const ProfilePage(),
      ];

  Future<void> _fetchUserName() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final snapshot = await _db.child("users/${user.uid}/name").get();

    if (snapshot.exists) {
      setState(() {
        userName = snapshot.value.toString();
      });
    } else {
      setState(() {
        userName = "User";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pages[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        selectedItemColor: Colors.redAccent,
        unselectedItemColor: Colors.grey,
        onTap: (index) {
          setState(() => _currentIndex = index);
        },
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: "Home"),
          BottomNavigationBarItem(icon: Icon(Icons.report), label: "Report"),
          BottomNavigationBarItem(icon: Icon(Icons.map), label: "Track"),
          BottomNavigationBarItem(
            icon: Icon(Icons.history), // Changed from shopping_cart
            label: "History", // Changed from Shop
          ),
          BottomNavigationBarItem(icon: Icon(Icons.person), label: "Profile"),
        ],
      ),
    );
  }
}

class DashboardPage extends StatelessWidget {
  final String userName;
  final Function(int) jumpToPage;

  const DashboardPage({
    super.key,
    required this.userName,
    required this.jumpToPage,
  });

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Fire Response Dashboard"),
        backgroundColor: Colors.redAccent,
        centerTitle: true,
        elevation: 3,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ListView(
          children: [
            // Animated Welcome Text
            AnimatedOpacity(
              duration: const Duration(seconds: 1),
              opacity: userName == "Loading..." ? 0.4 : 1,
              child: Text(
                "👋 Welcome, $userName",
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.redAccent,
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
            const SizedBox(height: 20),

            // Feature Grid
            GridView.count(
              crossAxisCount: size.width < 600 ? 2 : 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 15,
              crossAxisSpacing: 15,
              children: [
                _buildFeatureCard(
                  context,
                  icon: Icons.report,
                  title: "Report Fire",
                  subtitle: "Send fire alert instantly",
                  color: Colors.redAccent,
                  onTap: () => jumpToPage(1),
                ),
                _buildFeatureCard(
                  context,
                  icon: Icons.map,
                  title: "Track Incident",
                  subtitle: "View fire locations",
                  color: Colors.orange,
                  onTap: () => jumpToPage(2),
                ),
                _buildFeatureCard(
                  context,
                  icon: Icons.history, // Changed from shopping_cart
                  title: "Report History", // Changed from Online Shop
                  subtitle: "View your fire reports", // Changed subtitle
                  color: Colors.green,
                  onTap: () => jumpToPage(3),
                ),
                _buildFeatureCard(
                  context,
                  icon: Icons.person,
                  title: "Profile",
                  subtitle: "View and edit profile",
                  color: Colors.blueAccent,
                  onTap: () => jumpToPage(4),
                ),
              ],
            ),

            const SizedBox(height: 30),

            // Safety Tips
            const Text(
              "🔥 Safety Tips",
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.redAccent,
              ),
            ),

            const SizedBox(height: 10),

            _buildSafetyTip("Install a smoke detector in every room."),
            _buildSafetyTip("Keep a fire extinguisher within reach."),
            _buildSafetyTip("Never overload electrical sockets."),
            _buildSafetyTip("Have an escape plan for your home."),
            _buildSafetyTip("Avoid using water on electrical fires."),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required void Function() onTap,
  }) {
    return TweenAnimationBuilder(
      duration: const Duration(milliseconds: 600),
      tween: Tween<double>(begin: 0.85, end: 1),
      builder: (context, scale, child) {
        return Transform.scale(
          scale: scale,
          child: child,
        );
      },
      child: Card(
        elevation: 5,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: onTap,
          splashColor: color.withAlpha(50),
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircleAvatar(
                  backgroundColor: color.withAlpha(25),
                  radius: 30,
                  child: Icon(icon, color: color, size: 30),
                ),
                const SizedBox(height: 10),
                Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16)),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSafetyTip(String tip) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      elevation: 2,
      child: ListTile(
        leading:
            const Icon(Icons.local_fire_department, color: Colors.redAccent),
        title: Text(
          tip,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}