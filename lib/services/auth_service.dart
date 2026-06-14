
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final DatabaseReference _db = FirebaseDatabase.instance.ref();

  /// 🔹 REGISTER USER
  Future<String?> registerUser({
    required String name,
    required String email,
    required String phone,
    required String password
  }) async {
    try {
      // Create user with Firebase Auth
      UserCredential credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password.trim(),
      );

      User? user = credential.user;

      if (user != null) {
        // Save extra info to Realtime Database
        await _db.child('users/${user.uid}').set({
          'uid': user.uid,
          'name': name,
          'email': email,
          'phone': phone,
          'createdAt': DateTime.now().toIso8601String(),
        });
      }

      return null; // ✅ success (no error)
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          return 'This email is already registered.';
        case 'weak-password':
          return 'Password is too weak.';
        case 'invalid-email':
          return 'Invalid email format.';
        default:
          return e.message ?? 'Registration failed.';
      }
    } catch (e) {
      return 'Unexpected error: $e';
    }
  }

  /// 🔹 LOGIN USER
  Future<String?> loginUser({
    required String email,
    required String password,
  }) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password.trim(),
      );
      return null; // ✅ success
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'user-not-found':
          return 'No user found for this email.';
        case 'wrong-password':
          return 'Incorrect password.';
        case 'invalid-email':
          return 'Invalid email.';
        default:
          return e.message ?? 'Login failed.';
      }
    } catch (e) {
      return 'Unexpected error: $e';
    }
  }

  /// 🔹 LOGOUT
  Future<void> logout() async {
    await _auth.signOut();
  }

  /// 🔹 GET CURRENT USER
  User? get currentUser => _auth.currentUser;
}
