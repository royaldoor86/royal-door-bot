import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class AgeGatePage extends StatefulWidget {
  const AgeGatePage({super.key});

  @override
  State<AgeGatePage> createState() => _AgeGatePageState();
}

class _AgeGatePageState extends State<AgeGatePage> {
  DateTime? _birthDate;
  bool _isSaving = false;
  String? _error;

  DateTime get _latestAllowedBirthDate {
    final now = DateTime.now();
    return DateTime(now.year - 13, now.month, now.day - 1);
  }

  int _calculateAge(DateTime birthDate) {
    final now = DateTime.now();
    var age = now.year - birthDate.year;
    if (now.month < birthDate.month ||
        (now.month == birthDate.month && now.day < birthDate.day)) {
      age--;
    }
    return age;
  }

  Future<void> _pickBirthDate() async {
    final latest = _latestAllowedBirthDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(latest.year - 5, latest.month, latest.day),
      firstDate: DateTime(1900),
      lastDate: latest,
    );
    if (picked != null) {
      setState(() {
        _birthDate = picked;
        _error = null;
      });
    }
  }

  Future<void> _saveBirthDate() async {
    final birthDate = _birthDate;
    if (birthDate == null) {
      setState(() => _error = 'يرجى تحديد تاريخ الميلاد للمتابعة');
      return;
    }
    if (_calculateAge(birthDate) < 13) {
      await FirebaseAuth.instance.signOut();
      return;
    }

    setState(() => _isSaving = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'birthDate': Timestamp.fromDate(birthDate),
        'ageVerified': true,
        'ageVerifiedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (mounted) {
        Navigator.pushReplacementNamed(context, '/home');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذر حفظ التحقق العمري، حاول مرة أخرى');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('التحقق من العمر')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.verified_user_outlined, size: 72),
              const SizedBox(height: 20),
              const Text(
                'يجب أن يكون عمرك 13 عاماً أو أكثر لاستخدام الدردشة والغرف الصوتية.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: _isSaving ? null : _pickBirthDate,
                icon: const Icon(Icons.calendar_month),
                label: Text(_birthDate == null
                    ? 'تحديد تاريخ الميلاد'
                    : '${_birthDate!.day}/${_birthDate!.month}/${_birthDate!.year}'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Colors.red)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _isSaving ? null : _saveBirthDate,
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('متابعة'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
