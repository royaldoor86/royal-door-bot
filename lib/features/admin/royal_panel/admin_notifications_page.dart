import 'package:flutter/material.dart';
import '../../../services/notifications_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:royaldoor/widgets/stable_stream_builder.dart';
import 'package:royaldoor/widgets/admin_grid.dart';

/// صفحة إدارة الإشعارات الملكية (إرسال إشعار + سجل)
class AdminNotificationsPage extends StatefulWidget {
  const AdminNotificationsPage({super.key});

  @override
  State<AdminNotificationsPage> createState() => _AdminNotificationsPageState();
}

class _AdminNotificationsPageState extends State<AdminNotificationsPage> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _uidController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();
  String? _type;
  bool _loading = false;
  String? _resultMsg;
  bool _broadcastToAll = false;

  void _sendNotification() async {
    // Validate form
    if (_titleController.text.trim().isEmpty || _bodyController.text.trim().isEmpty) {
      setState(() {
        _resultMsg = 'الرجاء إدخال العنوان والمحتوى';
      });
      return;
    }
    
    if (!_broadcastToAll && _uidController.text.trim().isEmpty) {
      setState(() {
        _resultMsg = 'الرجاء إدخال معرف المستخدم';
      });
      return;
    }
    
    setState(() {
      _loading = true;
      _resultMsg = null;
    });
    try {
      if (_broadcastToAll) {
        // إرسال إشعار لجميع المستخدمين
        final result = await NotificationsService.sendBroadcastNotification(
          title: _titleController.text.trim(),
          body: _bodyController.text.trim(),
          type: _getNotificationType(_type),
          enablePush: true, // تفعيل Push notifications
          enableInApp: true,
        );
        setState(() {
          _resultMsg = 'تم إرسال الإشعار للجميع: ${result['successCount'] ?? 0} مستخدم';
        });
      } else {
        // استخدام الميزة الموسعة الجديدة لمستخدم واحد
        await NotificationsService.sendExtendedNotification(
          userId: _uidController.text.trim(),
          type: _getNotificationType(_type),
          title: _titleController.text.trim(),
          body: _bodyController.text.trim(),
          enablePush: true,
          enableEmail: _type == 'system' || _type == 'security',
        );
        setState(() {
          _resultMsg = 'تم الإرسال بنجاح';
        });
      }
    } catch (e) {
      setState(() {
        _resultMsg = 'خطأ: $e';
      });
    } finally {
      setState(() {
        _loading = false;
      });
    }
  }

  NotificationType _getNotificationType(String? type) {
    switch (type) {
      case 'system':
        return NotificationType.systemMaintenance;
      case 'security':
        return NotificationType.securityAlert;
      case 'promo':
        return NotificationType.general;
      default:
        return NotificationType.general;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة الإشعارات الملكية'),
        backgroundColor: Colors.purple,
        actions: const [
          Icon(Icons.broadcast_on_personal, color: Colors.white),
          SizedBox(width: 16),
        ],
      ),
      body: Container(
        color: const Color(0xFF021412), // Dark background matching the royal theme
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white10,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: CheckboxListTile(
                          title: const Text('إرسال لجميع المستخدمين'),
                          subtitle: const Text('سيتم إرسال الإشعار لكل المشتركين في التطبيق'),
                          value: _broadcastToAll,
                          onChanged: (value) => setState(() => _broadcastToAll = value ?? false),
                          controlAffinity: ListTileControlAffinity.leading,
                          tileColor: Colors.transparent,
                        ),
                      ),
                  if (!_broadcastToAll)
                    TextFormField(
                      controller: _uidController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                          labelText: 'معرّف المستخدم (uid)',
                          labelStyle: TextStyle(color: Colors.white70)),
                      validator: (v) => v == null || v.isEmpty ? 'مطلوب' : null,
                    ),
                  TextFormField(
                    controller: _titleController,
                    style: const TextStyle(color: Colors.white),
                    decoration:
                        const InputDecoration(
                          labelText: 'عنوان الإشعار',
                          labelStyle: TextStyle(color: Colors.white70)
                        ),
                    validator: (v) => v == null || v.isEmpty ? 'مطلوب' : null,
                  ),
                  TextFormField(
                    controller: _bodyController,
                    style: const TextStyle(color: Colors.white),
                    decoration:
                        const InputDecoration(
                          labelText: 'محتوى الإشعار',
                          labelStyle: TextStyle(color: Colors.white70)
                        ),
                    validator: (v) => v == null || v.isEmpty ? 'مطلوب' : null,
                    maxLines: 3,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: _type,
                    style: const TextStyle(color: Colors.white),
                    dropdownColor: const Color(0xFF021412),
                    items: const [
                      DropdownMenuItem(value: 'general', child: Text('عام', style: TextStyle(color: Colors.white))),
                      DropdownMenuItem(value: 'system', child: Text('نظام', style: TextStyle(color: Colors.white))),
                      DropdownMenuItem(value: 'security', child: Text('أمني', style: TextStyle(color: Colors.white))),
                      DropdownMenuItem(value: 'promo', child: Text('تسويقي', style: TextStyle(color: Colors.white))),
                    ],
                    onChanged: (v) => setState(() => _type = v),
                    decoration: const InputDecoration(
                      labelText: 'نوع الإشعار',
                      labelStyle: TextStyle(color: Colors.white70)
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _loading ? null : _sendNotification,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _broadcastToAll ? Colors.purple : null,
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                    ),
                    child: _loading
                        ? const CircularProgressIndicator()
                        : Text(_broadcastToAll ? 'إرسال للجميع 📢' : 'إرسال إشعار'),
                  ),
                  if (_resultMsg != null) ...[
                    const SizedBox(height: 8),
                    Text(_resultMsg!,
                        style: TextStyle(
                          color: _resultMsg!.contains('خطأ') ? Colors.red : Colors.green,
                          fontWeight: FontWeight.bold,
                        )),
                  ]
                ],
              ),
                ),
                const SizedBox(height: 16),
                const Divider(height: 32, color: Colors.white24),
                const Text('سجل آخر الإشعارات:', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 300, // Fixed height for the list to prevent overflow
                  child: StableStreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: NotificationsService.notificationsStream(
                        _uidController.text.trim()),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final docs = snapshot.data?.docs ?? [];
                      if (docs.isEmpty) {
                        return const Center(child: Text('لا يوجد إشعارات بعد', style: TextStyle(color: Colors.white70)));
                      }
                      return GridView.builder(
                  gridDelegate: adminGridDelegate(context,
                      childAspectRatio: 1.3, spacing: 8),
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: docs.length,
                        itemBuilder: (context, i) {
                          final n = docs[i].data();
                          return Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white10,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(n['title'] ?? '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12)),
                                    ),
                                    Text(n['type'] ?? '',
                                        style: const TextStyle(
                                            color: Colors.purpleAccent,
                                            fontSize: 10)),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Expanded(
                                  child: SingleChildScrollView(
                                    child: Text(n['body'] ?? '',
                                        style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11)),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
