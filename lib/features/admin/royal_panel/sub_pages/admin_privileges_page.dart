import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../../services/royal_privilege_service.dart';
import '../../../../services/notifications_service.dart';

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
        String privilegeTitle = id;
        for (final p in RoyalPrivilegeService.catalog) {
          if (p.id == id) {
            privilegeTitle = p.title;
            break;
          }
        }
        await NotificationsService.notifyRoyalGrant(
          userId: _selected!.id,
          title: value
              ? 'امتياز ملكي جديد مُنح لك 🎖️'
              : 'تعديل على امتيازاتك 📋',
          body: value
              ? 'قام الديوان الملكي بتفعيل امتياز "$privilegeTitle" في حسابك.'
              : 'قام الديوان الملكي بإيقاف امتياز "$privilegeTitle" في حسابك.',
        );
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
      await NotificationsService.notifyRoyalGrant(
        userId: _selected!.id,
        title: 'تحديث مستواك الملكي 📈',
        body:
            'قام الديوان الملكي بتحديث مستواك الملكي إلى ROYAL ${level.clamp(1, 30)}.',
      );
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
        body: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 700;
            final searchColumn = SizedBox(
              width: isWide ? 300 : double.infinity,
              height: isWide ? double.infinity : 220,
              child: _buildSearchColumn(),
            );
            final privilegePanel = _selected == null
                ? const Center(
                    child: Text('ابحث عن عضو لإدارة امتيازاته',
                        style: TextStyle(color: Colors.white38)))
                : _buildPrivilegePanel();
            if (isWide) {
              return Row(
                children: [
                  searchColumn,
                  const VerticalDivider(color: Colors.white12),
                  Expanded(child: privilegePanel),
                ],
              );
            }
            return Column(
              children: [
                searchColumn,
                const Divider(color: Colors.white12, height: 1),
                Expanded(child: privilegePanel),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSearchColumn() {
    return Column(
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
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.06),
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
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.search, color: Color(0xFFC5A059)),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 560
                  ? 3
                  : constraints.maxWidth >= 300
                      ? 2
                      : 1;
              return GridView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 2.0,
                ),
                itemCount: _results.length,
                itemBuilder: (context, i) {
                  final d = _results[i].data();
                  final selected = _selected?.id == _results[i].id;
                  return InkWell(
                    onTap: () => _select(_results[i]),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: selected
                            ? const Color(0xFFC5A059).withValues(alpha: 0.18)
                            : Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: selected
                                ? const Color(0xFFC5A059)
                                : Colors.white10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(d['name'] ?? '—',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold)),
                          const SizedBox(height: 2),
                          Text(
                              '${d['royalId'] ?? ''} • مستوى ${d['userLevel'] ?? 1}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 10)),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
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
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text('المستوى الملكي: ',
                      style: TextStyle(color: Colors.white70)),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(),
                    padding: EdgeInsets.zero,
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
                    constraints: const BoxConstraints(),
                    padding: EdgeInsets.zero,
                    onPressed: _saving || level >= 30
                        ? null
                        : () => _setLevel(level + 1),
                    icon: const Icon(Icons.add_circle,
                        color: Color(0xFFC5A059)),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _saving ? null : _resetAllOverrides,
                  icon: const Icon(Icons.restart_alt,
                      color: Colors.orangeAccent, size: 18),
                  label: const Text('إعادة ضبط التجاوزات',
                      style: TextStyle(color: Colors.orangeAccent)),
                ),
              ),
            ],
          ),
        ),
        // قائمة الامتيازات
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 700
                  ? 3
                  : constraints.maxWidth >= 360
                      ? 2
                      : 1;
              return GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.6,
                ),
                itemCount: RoyalPrivilegeService.catalog.length,
                itemBuilder: (context, i) {
                  final p = RoyalPrivilegeService.catalog[i];
                  final manual = settings[p.id];
                  final hasOverride =
                      settings.containsKey(p.id) && manual is bool;
                  final effective = RoyalPrivilegeService.hasPrivilege(
                    userLevel: level,
                    privilegeSettings: settings,
                    privileges: privileges,
                    id: p.id,
                  );
                  return Card(
                    color: Colors.white.withValues(alpha: 0.03),
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                            color: effective
                                ? p.color.withValues(alpha: 0.5)
                                : Colors.white10)),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(p.icon, color: p.color, size: 20),
                              const Spacer(),
                              PopupMenuButton<bool?>(
                                enabled: !_saving,
                                tooltip: hasOverride
                                    ? (manual == true
                                        ? 'مفعّل يدوياً'
                                        : 'ملغى يدوياً')
                                    : 'تلقائي',
                                icon: Icon(
                                  hasOverride
                                      ? (manual == true
                                          ? Icons.check_circle
                                          : Icons.cancel)
                                      : Icons.autorenew,
                                  color: hasOverride
                                      ? (manual == true
                                          ? Colors.greenAccent
                                          : Colors.redAccent)
                                      : Colors.white38,
                                  size: 20,
                                ),
                                onSelected: (v) => _setPrivilege(p.id, v),
                                itemBuilder: (ctx) => const [
                                  PopupMenuItem<bool?>(
                                      value: null, child: Text('تلقائي')),
                                  PopupMenuItem<bool?>(
                                      value: true, child: Text('تفعيل')),
                                  PopupMenuItem<bool?>(
                                      value: false, child: Text('إيقاف')),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Text(p.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    height: 1.2)),
                          ),
                          Text(
                              'يفتح عند رويال ${p.unlockLevel}'
                              '${hasOverride ? (manual == true ? ' • منح يدوي' : ' • ملغى يدوياً') : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: manual is bool
                                      ? Colors.amberAccent
                                      : Colors.white38,
                                  fontSize: 9)),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
