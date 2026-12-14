import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../services/royal_privilege_service.dart';

/// إدارة الامتيازات الملكية لكل مستخدم — تفعيل/إلغاء يدوي + ضبط المستوى
class AdminPrivilegesPage extends StatefulWidget {
  const AdminPrivilegesPage({super.key});

  @override
  State<AdminPrivilegesPage> createState() => _AdminPrivilegesPageState();
}

class _AdminPrivilegesPageState extends State<AdminPrivilegesPage> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final TextEditingController _searchCtrl = TextEditingController();
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _results = [];
  QueryDocumentSnapshot<Map<String, dynamic>>? _selected;
  Map<String, dynamic> _userData = {};
  bool _searching = false;
  bool _saving = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() => _searching = true);
    try {
      final byRoyal = await _db
          .collection('users')
          .where('royalId', isEqualTo: q)
          .limit(5)
          .get();
      final byName = await _db
          .collection('users')
          .where('name', isEqualTo: q)
          .limit(5)
          .get();
      final seen = <String>{};
      _results = [...byRoyal.docs, ...byName.docs]
          .where((d) => seen.add(d.id))
          .toList();
    } catch (_) {
      _results = [];
    }
    setState(() => _searching = false);
  }

  void _select(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    setState(() {
      _selected = doc;
      _userData = doc.data();
    });
  }

  Future<void> _setPrivilege(String id, bool? value) async {
    if (_selected == null) return;
    setState(() => _saving = true);
    try {
      // null => حذف التجاوز اليدوي والعودة لقاعدة المستوى
      if (value == null) {
        await _selected!.reference.update({
          'privilegeSettings.$id': FieldValue.delete(),
        });
      } else {
        await _selected!.reference.update({
          'privilegeSettings.$id': value,
        });
      }
      final fresh = await _selected!.reference.get();
      setState(() => _userData = fresh.data() ?? {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('خطأ: $e')));
      }
    }
    setState(() => _saving = false);
  }

  Future<void> _setLevel(int level) async {
    if (_selected == null) return;
    setState(() => _saving = true);
    try {
      await _selected!.reference.update({
        'userLevel': level.clamp(1, 30),
        'lastAdminLevelUpdateAt': FieldValue.serverTimestamp(),
      });
      final fresh = await _selected!.reference.get();
      setState(() => _userData = fresh.data() ?? {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('خطأ: $e')));
      }
    }
    setState(() => _saving = false);
  }

  Future<void> _resetAllOverrides() async {
    if (_selected == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        title: const Text('إعادة الضبط',
            style: TextStyle(color: Colors.white)),
        content: const Text(
            'سيتم حذف كل التجاوزات اليدوية للامتيازات والعودة لقاعدة المستوى فقط.',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _saving = true);
    try {
      final updates = <String, dynamic>{};
      for (final p in RoyalPrivilegeService.catalog) {
        updates['privilegeSettings.${p.id}'] = FieldValue.delete();
      }
      await _selected!.reference.update(updates);
      final fresh = await _selected!.reference.get();
      setState(() => _userData = fresh.data() ?? {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('خطأ: $e')));
      }
    }
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF021412),
        appBar: AppBar(
          backgroundColor: const Color(0xFF042F2C),
          title: const Text('إدارة الامتيازات الملكية',
              style: TextStyle(color: Colors.white)),
        ),
        body: Row(
          children: [
            // عمود البحث
            SizedBox(
              width: 300,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              hintText: 'Royal ID أو الاسم',
                              hintStyle:
                                  const TextStyle(color: Colors.white38),
                              filled: true,
                              fillColor:
                                  Colors.white.withValues(alpha: 0.06),
                              border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide.none),
                            ),
                            onSubmitted: (_) => _search(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: _searching ? null : _search,
                          icon: _searching
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2))
                              : const Icon(Icons.search,
                                  color: Color(0xFFC5A059)),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _results.length,
                      itemBuilder: (context, i) {
                        final d = _results[i].data();
                        final selected = _selected?.id == _results[i].id;
                        return ListTile(
                          dense: true,
                          selected: selected,
                          selectedTileColor:
                              const Color(0xFFC5A059).withValues(alpha: 0.15),
                          title: Text(d['name'] ?? '—',
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 13)),
                          subtitle: Text(
                              '${d['royalId'] ?? ''} • مستوى ${d['userLevel'] ?? 1}',
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 11)),
                          onTap: () => _select(_results[i]),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            const VerticalDivider(color: Colors.white12),
            // عمود الامتيازات
            Expanded(
              child: _selected == null
                  ? const Center(
                      child: Text('ابحث عن عضو لإدارة امتيازاته',
                          style: TextStyle(color: Colors.white38)))
                  : _buildPrivilegePanel(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrivilegePanel() {
    final level = ((_userData['userLevel'] ?? _userData['level'] ?? 1) as num)
        .toInt()
        .clamp(1, 30);
    final settings = Map<String, dynamic>.from(
        _userData['privilegeSettings'] as Map? ?? {});
    final privileges =
        _userData['privileges'] as List? ?? const [];

    return Column(
      children: [
        // رأس المستخدم + المستوى
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          color: Colors.white.withValues(alpha: 0.04),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_userData['name'] ?? '—',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold)),
              Text(
                  'Royal ID: ${_userData['royalId'] ?? '—'} • XP: ${_userData['royalXP'] ?? 0}',
                  style: const TextStyle(
                      color: Colors.white54, fontSize: 12)),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Text('المستوى الملكي: ',
                      style: TextStyle(color: Colors.white70)),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _saving
                        ? null
                        : () => _setLevel(level - 1),
                    icon: const Icon(Icons.remove_circle,
                        color: Color(0xFFC5A059)),
                  ),
                  Text('$level',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold)),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _saving || level >= 30
                        ? null
                        : () => _setLevel(level + 1),
                    icon: const Icon(Icons.add_circle,
                        color: Color(0xFFC5A059)),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _saving ? null : _resetAllOverrides,
                    icon: const Icon(Icons.restart_alt,
                        color: Colors.orangeAccent, size: 18),
                    label: const Text('إعادة ضبط التجاوزات',
                        style: TextStyle(color: Colors.orangeAccent)),
                  ),
                ],
              ),
            ],
          ),
        ),
        // قائمة الامتيازات
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: RoyalPrivilegeService.catalog.length,
            itemBuilder: (context, i) {
              final p = RoyalPrivilegeService.catalog[i];
              final manual = settings[p.id];
              final hasOverride = settings.containsKey(p.id) && manual is bool;
              final effective = RoyalPrivilegeService.hasPrivilege(
                userLevel: level,
                privilegeSettings: settings,
                privileges: privileges,
                id: p.id,
              );
              return Card(
                color: Colors.white.withValues(alpha: 0.03),
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                        color: effective
                            ? p.color.withValues(alpha: 0.5)
                            : Colors.white10)),
                child: ListTile(
                  dense: true,
                  leading: Icon(p.icon, color: p.color, size: 22),
                  title: Text(p.title,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 13)),
                  subtitle: Text(
                      'يفتح عند رويال ${p.unlockLevel}'
                      '${hasOverride ? (manual == true ? ' • منح يدوي' : ' • ملغى يدوياً') : ''}',
                      style: TextStyle(
                          color: manual is bool
                              ? Colors.amberAccent
                              : Colors.white38,
                          fontSize: 10)),
                  trailing: SegmentedButton<bool?>(
                    segments: const [
                      ButtonSegment(value: null, label: Text('تلقائي')),
                      ButtonSegment(value: true, label: Text('تفعيل')),
                      ButtonSegment(value: false, label: Text('إيقاف')),
                    ],
                    selected: {hasOverride ? manual : null},
                    onSelectionChanged: _saving
                        ? null
                        : (s) => _setPrivilege(p.id, s.first),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
