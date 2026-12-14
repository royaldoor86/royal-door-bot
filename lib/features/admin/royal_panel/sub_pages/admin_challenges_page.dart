import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:firebase_storage/firebase_storage.dart';
import 'admin_challenge_leaderboard_page.dart';

class AdminChallengesPage extends StatefulWidget {
  const AdminChallengesPage({super.key});

  @override
  State<AdminChallengesPage> createState() => _AdminChallengesPageState();
}

class _AdminChallengesPageState extends State<AdminChallengesPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final Color bgColor = const Color(0xFF0A1F1C);
  final Color goldColor = const Color(0xFFD4AF37);

  // Challenge Form State
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _prizeCtrl = TextEditingController();
  final TextEditingController _hoursCtrl = TextEditingController(text: '24');
  final TextEditingController _detailsCtrl = TextEditingController();
  final TextEditingController _conditionsCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();
  File? _selectedImage;
  String _selectedCurrency = 'points';
  bool _isUploading = false;
  String _filterStatus = 'all'; // all, active, ended
  
  // Pagination
  final int _pageSize = 20;
  DocumentSnapshot? _lastDocument;
  bool _hasMore = true;
  bool _isLoadingMore = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _titleCtrl.dispose();
    _prizeCtrl.dispose();
    _hoursCtrl.dispose();
    _detailsCtrl.dispose();
    _conditionsCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: const Text(
            'إدارة التحديات',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          centerTitle: true,
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: goldColor,
            labelColor: goldColor,
            unselectedLabelColor: Colors.white38,
            tabs: const [
              Tab(text: 'تفعيل تحدي'),
              Tab(text: 'التحديات النشطة'),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: [
            _buildCreateChallengeTab(),
            _buildActiveChallengesTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildCreateChallengeTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isSmallScreen = constraints.maxWidth < 600;
        final isTablet = constraints.maxWidth >= 600 && constraints.maxWidth < 900;
        
        return Column(
          children: [
            // Top fixed button
            Container(
              padding: EdgeInsets.all(isSmallScreen ? 16 : 24),
              decoration: BoxDecoration(
                color: bgColor,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: SizedBox(
                width: double.infinity,
                height: isSmallScreen ? 50 : 56,
                child: ElevatedButton(
                  onPressed: _isUploading ? null : _launchChallenge,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: goldColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isUploading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
                          ),
                        )
                      : Text(
                          'تفعيل التحدي',
                          style: TextStyle(
                            color: Colors.black,
                            fontSize: isSmallScreen ? 16 : 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ),
            // Scrollable content
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(isSmallScreen ? 16 : 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تفعيل تحدي الألعاب التنافسية',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isSmallScreen ? 20 : 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: isSmallScreen ? 16 : 20),
                    _buildInputField(_titleCtrl, 'عنوان التحدي', Icons.emoji_events),
                    SizedBox(height: isSmallScreen ? 12 : 15),
                    _buildImagePicker(),
                    SizedBox(height: isSmallScreen ? 12 : 15),
                    _buildInputField(_prizeCtrl, 'قيمة الهدية الممنوحة', Icons.card_giftcard, isNumber: true),
                    SizedBox(height: isSmallScreen ? 12 : 15),
                    _buildInputField(_hoursCtrl, 'المدة الزمنية (ساعات)', Icons.timer, isNumber: true),
                    SizedBox(height: isSmallScreen ? 12 : 15),
                    _buildInputField(_detailsCtrl, 'تفاصيل التحدي', Icons.description, maxLines: 3),
                    SizedBox(height: isSmallScreen ? 12 : 15),
                    _buildInputField(_conditionsCtrl, 'شروط التحدي', Icons.rule, maxLines: 3),
                    SizedBox(height: isSmallScreen ? 16 : 20),
                    const Text(
                      'نوع الجائزة:',
                      style: TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('نقاط 🍎'),
                          selected: _selectedCurrency == 'points',
                          onSelected: (selected) {
                            setState(() => _selectedCurrency = 'points');
                          },
                          selectedColor: goldColor,
                          labelStyle: TextStyle(
                            color: _selectedCurrency == 'points' ? Colors.black : Colors.white,
                          ),
                        ),
                        ChoiceChip(
                          label: const Text('نجوم 🪙'),
                          selected: _selectedCurrency == 'stars',
                          onSelected: (selected) {
                            setState(() => _selectedCurrency = 'stars');
                          },
                          selectedColor: goldColor,
                          labelStyle: TextStyle(
                            color: _selectedCurrency == 'stars' ? Colors.black : Colors.white,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: isSmallScreen ? 20 : 30),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildActiveChallengesTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isSmallScreen = constraints.maxWidth < 600;
        final isTablet = constraints.maxWidth >= 600 && constraints.maxWidth < 900;
        
        return Column(
          children: [
            // Search and Filter Section
            Padding(
              padding: EdgeInsets.all(isSmallScreen ? 12 : 16),
              child: Column(
                children: [
                  // Search Bar
                  TextField(
                    controller: _searchCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'بحث في التحديات...',
                      hintStyle: const TextStyle(color: Colors.white38),
                      prefixIcon: const Icon(Icons.search, color: Colors.white38),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: isSmallScreen ? 12 : 16,
                        vertical: isSmallScreen ? 12 : 14,
                      ),
                    ),
                    onChanged: (value) => setState(() {}),
                  ),
                  SizedBox(height: isSmallScreen ? 10 : 12),
                  // Filter Chips
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChip(
                        label: const Text('الكل'),
                        selected: _filterStatus == 'all',
                        onSelected: (selected) => setState(() => _filterStatus = 'all'),
                        selectedColor: goldColor,
                        labelStyle: TextStyle(
                          color: _filterStatus == 'all' ? Colors.black : Colors.white,
                        ),
                      ),
                      FilterChip(
                        label: const Text('نشط'),
                        selected: _filterStatus == 'active',
                        onSelected: (selected) => setState(() => _filterStatus = 'active'),
                        selectedColor: Colors.green,
                        labelStyle: TextStyle(
                          color: _filterStatus == 'active' ? Colors.black : Colors.white,
                        ),
                      ),
                      FilterChip(
                        label: const Text('منتهي'),
                        selected: _filterStatus == 'ended',
                        onSelected: (selected) => setState(() => _filterStatus = 'ended'),
                        selectedColor: Colors.red,
                        labelStyle: TextStyle(
                          color: _filterStatus == 'ended' ? Colors.black : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Challenges List
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: _db
                    .collection('challenges')
                    .orderBy('startAt', descending: true)
                    .limit(_pageSize)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator(color: Colors.white));
                  }

                  final challenges = snapshot.data!.docs;
                  
                  // Update pagination state
                  if (challenges.isNotEmpty) {
                    _lastDocument = challenges.last;
                    _hasMore = challenges.length == _pageSize;
                  } else {
                    _hasMore = false;
                  }
                  
                  // Apply filters
                  var filteredChallenges = challenges;
                  if (_filterStatus != 'all') {
                    filteredChallenges = challenges.where((doc) {
                      final data = doc.data() as Map<String, dynamic>;
                      final isActive = data['isActive'] ?? false;
                      return _filterStatus == 'active' ? isActive : !isActive;
                    }).toList();
                  }
                  
                  // Apply search
                  if (_searchCtrl.text.isNotEmpty) {
                    final searchLower = _searchCtrl.text.toLowerCase();
                    filteredChallenges = filteredChallenges.where((doc) {
                      final data = doc.data() as Map<String, dynamic>;
                      final title = (data['title'] ?? '').toString().toLowerCase();
                      return title.contains(searchLower);
                    }).toList();
                  }

                  if (filteredChallenges.isEmpty) {
                    return Center(
                      child: Text(
                        'لا توجد تحديات',
                        style: TextStyle(
                          color: Colors.white38, 
                          fontSize: isSmallScreen ? 14 : 16,
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: [
                      Expanded(
                        child: ListView.builder(
                          padding: EdgeInsets.all(isSmallScreen ? 12 : 16),
                          itemCount: filteredChallenges.length,
                          itemBuilder: (context, index) {
                            final challenge = filteredChallenges[index];
                            final data = challenge.data() as Map<String, dynamic>;
                            final isActive = data['isActive'] ?? false;

                            return Card(
                              margin: EdgeInsets.only(bottom: isSmallScreen ? 12 : 16),
                              color: const Color(0xFF1A242F),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(isSmallScreen ? 12 : 16),
                                side: BorderSide(
                                  color: isActive ? goldColor : Colors.white24,
                                  width: 2,
                                ),
                              ),
                              child: Padding(
                                padding: EdgeInsets.all(isSmallScreen ? 12 : 16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        if (data['imageUrl'] != null && data['imageUrl'].isNotEmpty)
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(isSmallScreen ? 10 : 12),
                                            child: Image.network(
                                              data['imageUrl'],
                                              width: isSmallScreen ? 50 : 60,
                                              height: isSmallScreen ? 50 : 60,
                                              fit: BoxFit.cover,
                                              errorBuilder: (context, error, stackTrace) {
                                                return Container(
                                                  width: isSmallScreen ? 50 : 60,
                                                  height: isSmallScreen ? 50 : 60,
                                                  decoration: BoxDecoration(
                                                    color: goldColor.withValues(alpha: 0.2),
                                                    borderRadius: BorderRadius.circular(isSmallScreen ? 10 : 12),
                                                  ),
                                                  child: Icon(Icons.emoji_events, color: goldColor, size: isSmallScreen ? 24 : 30),
                                                );
                                              },
                                            ),
                                          )
                                        else
                                          Container(
                                            width: isSmallScreen ? 50 : 60,
                                            height: isSmallScreen ? 50 : 60,
                                            decoration: BoxDecoration(
                                              color: goldColor.withValues(alpha: 0.2),
                                              borderRadius: BorderRadius.circular(isSmallScreen ? 10 : 12),
                                            ),
                                            child: Icon(Icons.emoji_events, color: goldColor, size: isSmallScreen ? 24 : 30),
                                          ),
                                        SizedBox(width: isSmallScreen ? 12 : 16),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                data['title'] ?? 'تحدي',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: isSmallScreen ? 16 : 18,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              SizedBox(height: isSmallScreen ? 6 : 8),
                                              Text(
                                                '${data['prize']} ${data['currency'] == 'points' ? '🍎' : '🪙'}',
                                                style: TextStyle(
                                                  color: goldColor,
                                                  fontSize: isSmallScreen ? 12 : 14,
                                                ),
                                              ),
                                              SizedBox(height: isSmallScreen ? 4 : 6),
                                              StreamBuilder<QuerySnapshot>(
                                                stream: _db
                                                    .collection('challenge_logs')
                                                    .where('challengeId', isEqualTo: challenge.id)
                                                    .snapshots(),
                                                builder: (context, participantsSnapshot) {
                                                  final participantCount = participantsSnapshot.data?.docs.length ?? 0;
                                                  return Text(
                                                    'المشاركون: $participantCount',
                                                    style: TextStyle(
                                                      color: Colors.white54,
                                                      fontSize: isSmallScreen ? 10 : 12,
                                                    ),
                                                  );
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: isSmallScreen ? 10 : 12,
                                            vertical: isSmallScreen ? 4 : 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isActive ? Colors.green.withValues(alpha: 0.2) : Colors.red.withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(20),
                                            border: Border.all(
                                              color: isActive ? Colors.green : Colors.red,
                                              width: 1,
                                            ),
                                          ),
                                          child: Text(
                                            isActive ? 'نشط' : 'منتهي',
                                            style: TextStyle(
                                              color: isActive ? Colors.green : Colors.red,
                                              fontSize: isSmallScreen ? 10 : 12,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: isSmallScreen ? 12 : 16),
                                    if (data['details'] != null && data['details'].toString().isNotEmpty)
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'التفاصيل:',
                                            style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            data['details'] ?? '',
                                            style: TextStyle(color: Colors.white, fontSize: isSmallScreen ? 11 : 12),
                                          ),
                                          SizedBox(height: isSmallScreen ? 6 : 8),
                                        ],
                                      ),
                                    if (data['conditions'] != null && data['conditions'].toString().isNotEmpty)
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'الشروط:',
                                            style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.bold),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            data['conditions'] ?? '',
                                            style: TextStyle(color: Colors.white, fontSize: isSmallScreen ? 11 : 12),
                                          ),
                                          SizedBox(height: isSmallScreen ? 6 : 8),
                                        ],
                                      ),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'المدة: ${data['endAt'] != null ? _formatDuration(data['endAt']) : '---'}',
                                          style: TextStyle(color: Colors.white38, fontSize: isSmallScreen ? 10 : 12),
                                        ),
                                        Expanded(
                                          child: Wrap(
                                            spacing: isSmallScreen ? 4 : 6,
                                            runSpacing: isSmallScreen ? 4 : 6,
                                            alignment: WrapAlignment.end,
                                            children: [
                                              if (isActive)
                                                SizedBox(
                                                  height: isSmallScreen ? 24 : 28,
                                                  child: ElevatedButton.icon(
                                                    onPressed: () => _extendChallenge(challenge.id, data),
                                                    icon: Icon(Icons.access_time, size: isSmallScreen ? 10 : 12),
                                                    label: Text('تمديد', style: TextStyle(fontSize: isSmallScreen ? 9 : 10)),
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: Colors.blue,
                                                      padding: EdgeInsets.symmetric(horizontal: isSmallScreen ? 6 : 8, vertical: isSmallScreen ? 3 : 4),
                                                      minimumSize: Size.zero,
                                                    ),
                                                  ),
                                                ),
                                              SizedBox(
                                                height: isSmallScreen ? 24 : 28,
                                                child: ElevatedButton.icon(
                                                  onPressed: () => _editChallenge(challenge.id, data),
                                                  icon: Icon(Icons.edit, size: isSmallScreen ? 10 : 12),
                                                  label: Text('تعديل', style: TextStyle(fontSize: isSmallScreen ? 9 : 10)),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Colors.orange,
                                                    padding: EdgeInsets.symmetric(horizontal: isSmallScreen ? 6 : 8, vertical: isSmallScreen ? 3 : 4),
                                                    minimumSize: Size.zero,
                                                  ),
                                                ),
                                              ),
                                              if (isActive)
                                                SizedBox(
                                                  height: isSmallScreen ? 24 : 28,
                                                  child: ElevatedButton.icon(
                                                    onPressed: () => _endChallenge(challenge.id),
                                                    icon: Icon(Icons.stop, size: isSmallScreen ? 10 : 12),
                                                    label: Text('إنهاء', style: TextStyle(fontSize: isSmallScreen ? 9 : 10)),
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: Colors.red,
                                                      padding: EdgeInsets.symmetric(horizontal: isSmallScreen ? 6 : 8, vertical: isSmallScreen ? 3 : 4),
                                                      minimumSize: Size.zero,
                                                    ),
                                                  ),
                                                ),
                                              SizedBox(
                                                height: isSmallScreen ? 24 : 28,
                                                child: ElevatedButton.icon(
                                                  onPressed: () => _deleteChallenge(challenge.id),
                                                  icon: Icon(Icons.delete, size: isSmallScreen ? 10 : 12),
                                                  label: Text('حذف', style: TextStyle(fontSize: isSmallScreen ? 9 : 10)),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Colors.grey,
                                                    padding: EdgeInsets.symmetric(horizontal: isSmallScreen ? 6 : 8, vertical: isSmallScreen ? 3 : 4),
                                                    minimumSize: Size.zero,
                                                  ),
                                                ),
                                              ),
                                              SizedBox(
                                                height: isSmallScreen ? 24 : 28,
                                                child: ElevatedButton.icon(
                                                  onPressed: () {
                                                    Navigator.push(
                                                      context,
                                                      MaterialPageRoute(
                                                        builder: (context) => AdminChallengeLeaderboardPage(
                                                          challengeId: challenge.id,
                                                          challengeData: data,
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                  icon: Icon(Icons.leaderboard, size: isSmallScreen ? 10 : 12),
                                                  label: Text('المتصدرين', style: TextStyle(fontSize: isSmallScreen ? 9 : 10)),
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Colors.purple,
                                                    padding: EdgeInsets.symmetric(horizontal: isSmallScreen ? 6 : 8, vertical: isSmallScreen ? 3 : 4),
                                                    minimumSize: Size.zero,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      if (_hasMore && !_isLoadingMore)
                        Padding(
                          padding: EdgeInsets.all(isSmallScreen ? 12 : 16),
                          child: ElevatedButton(
                            onPressed: () => _loadMoreChallenges(),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: goldColor,
                              minimumSize: Size(double.infinity, isSmallScreen ? 44 : 48),
                            ),
                            child: Text(
                              'تحميل المزيد',
                              style: TextStyle(
                                color: Colors.black,
                                fontSize: isSmallScreen ? 14 : 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      if (_isLoadingMore)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(child: CircularProgressIndicator(color: Colors.white)),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildInputField(TextEditingController controller, String hint, IconData icon,
      {bool isNumber = false, int maxLines = 1}) {
    return TextField(
      controller: controller,
      keyboardType: isNumber ? TextInputType.number : TextInputType.multiline,
      maxLines: maxLines,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white38),
        prefixIcon: Icon(icon, color: goldColor),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _buildImagePicker() {
    return GestureDetector(
      onTap: _pickImage,
      child: Container(
        height: 150,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: goldColor.withValues(alpha: 0.3),
            width: 2,
          ),
        ),
        child: _selectedImage != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(_selectedImage!, fit: BoxFit.cover, width: double.infinity),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_photo_alternate, color: goldColor, size: 40),
                  const SizedBox(height: 8),
                  Text(
                    'اضغط لاختيار صورة',
                    style: TextStyle(color: Colors.white38, fontSize: 14),
                  ),
                ],
              ),
      ),
    );
  }

  String _formatDuration(dynamic endTime) {
    if (endTime == null) return '---';
    final timestamp = endTime is Timestamp ? endTime : Timestamp.fromDate(endTime);
    final endDateTime = timestamp.toDate();
    final remaining = endDateTime.difference(DateTime.now());
    
    if (remaining.isNegative) return 'منتهي';
    
    if (remaining.inDays > 0) {
      return '${remaining.inDays} يوم';
    } else if (remaining.inHours > 0) {
      return '${remaining.inHours} ساعة';
    } else {
      return '${remaining.inMinutes} دقيقة';
    }
  }

  Future<void> _pickImage() async {
    final XFile? image = await _imagePicker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      setState(() {
        _selectedImage = File(image.path);
      });
    }
  }

  Future<String?> _uploadImage(File image) async {
    try {
      final storageRef = FirebaseStorage.instance
          .ref()
          .child('challenge_images/${DateTime.now().millisecondsSinceEpoch}.jpg');
      
      final uploadTask = storageRef.putFile(image);
      final snapshot = await uploadTask;
      final downloadUrl = await snapshot.ref.getDownloadURL();
      return downloadUrl;
    } catch (e) {
      print('Error uploading image: $e');
      return null;
    }
  }

  Future<void> _launchChallenge() async {
    final title = _titleCtrl.text.trim();
    final prize = int.tryParse(_prizeCtrl.text.trim()) ?? 0;
    final hours = int.tryParse(_hoursCtrl.text.trim()) ?? 24;

    if (title.isEmpty || prize <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يرجى إدخال عنوان وجائزة صحيحة'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isUploading = true);

    try {
      String? imageUrl;
      if (_selectedImage != null) {
        imageUrl = await _uploadImage(_selectedImage!);
      }

      await _db.collection('challenges').add({
        'title': title,
        'imageUrl': imageUrl ?? '',
        'prize': prize,
        'currency': _selectedCurrency,
        'details': _detailsCtrl.text.trim(),
        'conditions': _conditionsCtrl.text.trim(),
        'startAt': FieldValue.serverTimestamp(),
        'endAt': Timestamp.fromDate(DateTime.now().add(Duration(hours: hours))),
        'isActive': true,
        'type': 'engagement_challenge',
        'targetCount': 1,
      });

      _titleCtrl.clear();
      _prizeCtrl.clear();
      _hoursCtrl.text = '24';
      _detailsCtrl.clear();
      _conditionsCtrl.clear();
      setState(() {
        _selectedImage = null;
        _isUploading = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم تفعيل التحدي بنجاح 🏆'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      setState(() => _isUploading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _loadMoreChallenges() async {
    if (_isLoadingMore || !_hasMore || _lastDocument == null) return;

    setState(() => _isLoadingMore = true);

    try {
      final snapshot = await _db
          .collection('challenges')
          .orderBy('startAt', descending: true)
          .startAfterDocument(_lastDocument!)
          .limit(_pageSize)
          .get();

      if (snapshot.docs.isNotEmpty) {
        _lastDocument = snapshot.docs.last;
        _hasMore = snapshot.docs.length == _pageSize;
      } else {
        _hasMore = false;
      }
    } catch (e) {
      print('Error loading more challenges: $e');
    } finally {
      setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _endChallenge(String challengeId) async {
    try {
      await _db.collection('challenges').doc(challengeId).update({
        'isActive': false,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم إنهاء التحدي'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteChallenge(String challengeId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A242F),
        title: const Text('تأكيد الحذف', style: TextStyle(color: Colors.white)),
        content: const Text('هل أنت متأكد من حذف هذا التحدي؟', style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _db.collection('challenges').doc(challengeId).delete();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم حذف التحدي'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('خطأ: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _extendChallenge(String challengeId, Map<String, dynamic> data) async {
    final hoursCtrl = TextEditingController(text: '24');
    
    final hours = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A242F),
        title: const Text('تمديد التحدي', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: hoursCtrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'عدد الساعات للإضافة',
                labelStyle: const TextStyle(color: Colors.white70),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.05),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white)),
          ),
          ElevatedButton(
            onPressed: () {
              final hours = int.tryParse(hoursCtrl.text);
              Navigator.pop(context, hours);
            },
            style: ElevatedButton.styleFrom(backgroundColor: goldColor),
            child: const Text('تمديد', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );

    if (hours != null && hours > 0) {
      try {
        final currentEndTime = data['endAt'] as Timestamp?;
        if (currentEndTime != null) {
          final newEndTime = currentEndTime.toDate().add(Duration(hours: hours));
          await _db.collection('challenges').doc(challengeId).update({
            'endAt': Timestamp.fromDate(newEndTime),
          });

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('تم تمديد التحدي $hours ساعة'),
                backgroundColor: Colors.green,
              ),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('خطأ: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _editChallenge(String challengeId, Map<String, dynamic> data) async {
    final titleCtrl = TextEditingController(text: data['title'] ?? '');
    final prizeCtrl = TextEditingController(text: data['prize']?.toString() ?? '');
    final detailsCtrl = TextEditingController(text: data['details'] ?? '');
    final conditionsCtrl = TextEditingController(text: data['conditions'] ?? '');
    String currency = data['currency'] ?? 'points';
    File? newImage;

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A242F),
        title: const Text('تعديل التحدي', style: TextStyle(color: Colors.white)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setModalState) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Image Picker
                  GestureDetector(
                    onTap: () async {
                      final XFile? image = await _imagePicker.pickImage(source: ImageSource.gallery);
                      if (image != null) {
                        setModalState(() => newImage = File(image.path));
                      }
                    },
                    child: Container(
                      height: 120,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: goldColor.withValues(alpha: 0.3),
                          width: 2,
                        ),
                      ),
                      child: newImage != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(newImage!, fit: BoxFit.cover, width: double.infinity),
                            )
                          : data['imageUrl'] != null && data['imageUrl'].isNotEmpty
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.network(
                                    data['imageUrl'],
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    errorBuilder: (context, error, stackTrace) {
                                      return Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.add_photo_alternate, color: goldColor, size: 40),
                                          const SizedBox(height: 8),
                                          Text('اضغط لتغيير الصورة', style: TextStyle(color: Colors.white38, fontSize: 12)),
                                        ],
                                      );
                                    },
                                  ),
                                )
                              : Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.add_photo_alternate, color: goldColor, size: 40),
                                    const SizedBox(height: 8),
                                    Text('اضغط لاختيار صورة', style: TextStyle(color: Colors.white38, fontSize: 12)),
                                  ],
                                ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'العنوان',
                      labelStyle: const TextStyle(color: Colors.white70),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: prizeCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'الجائزة',
                      labelStyle: const TextStyle(color: Colors.white70),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: detailsCtrl,
                    maxLines: 3,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'التفاصيل',
                      labelStyle: const TextStyle(color: Colors.white70),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: conditionsCtrl,
                    maxLines: 3,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'الشروط',
                      labelStyle: const TextStyle(color: Colors.white70),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text('نوع الجائزة:', style: TextStyle(color: Colors.white70)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('نقاط 🍎'),
                        selected: currency == 'points',
                        onSelected: (selected) => setModalState(() => currency = 'points'),
                        selectedColor: goldColor,
                        labelStyle: TextStyle(
                          color: currency == 'points' ? Colors.black : Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('نجوم 🪙'),
                        selected: currency == 'stars',
                        onSelected: (selected) => setModalState(() => currency = 'stars'),
                        selectedColor: goldColor,
                        labelStyle: TextStyle(
                          color: currency == 'stars' ? Colors.black : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء', style: TextStyle(color: Colors.white)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: goldColor),
            child: const Text('حفظ', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );

    if (result == true) {
      try {
        final updateData = {
          'title': titleCtrl.text.trim(),
          'prize': int.tryParse(prizeCtrl.text.trim()) ?? 0,
          'details': detailsCtrl.text.trim(),
          'conditions': conditionsCtrl.text.trim(),
          'currency': currency,
        };

        // Upload new image if selected
        if (newImage != null) {
          final imageUrl = await _uploadImage(newImage!);
          if (imageUrl != null) {
            updateData['imageUrl'] = imageUrl;
          }
        }

        await _db.collection('challenges').doc(challengeId).update(updateData);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم تحديث التحدي بنجاح'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('خطأ: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }
}
