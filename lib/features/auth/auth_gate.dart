import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../main.dart';
import 'auth_page.dart';
import 'age_gate_page.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StableStreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasData) {
          return const _AgeVerifiedContent();
        } else {
          return const AuthPage();
        }
      },
    );
  }
}

class _AgeVerifiedContent extends StatelessWidget {
  const _AgeVerifiedContent();

  int _calculateAge(DateTime birthDate) {
    final now = DateTime.now();
    var age = now.year - birthDate.year;
    if (now.month < birthDate.month ||
        (now.month == birthDate.month && now.day < birthDate.day)) {
      age--;
    }
    return age;
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const AuthPage();

    return StableStreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = snapshot.data?.data();
        final birthDate = (data?['birthDate'] as Timestamp?)?.toDate();
        if (birthDate == null) return const AgeGatePage();
        if (_calculateAge(birthDate) < 13) {
          FirebaseAuth.instance.signOut();
          return const Center(child: CircularProgressIndicator());
        }
        return const MainNavigation();
      },
    );
  }
}
