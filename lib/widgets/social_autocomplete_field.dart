import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../services/social_suggestion_service.dart';

/// حقل نصي مع إكمال تلقائي لـ @ (المستخدمين) و # (الهاشتاقات)
///
/// يظهر اقتراحات عائمة فوق الحقل عند كتابة @ أو #.
class SocialAutocompleteField extends StatefulWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final InputDecoration? decoration;
  final TextStyle? style;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool? enabled;
  final bool autofocus;
  final TextDirection? textDirection;
  final EdgeInsets? scrollPadding;
  final TextCapitalization textCapitalization;
  final bool expands;
  final bool readOnly;
  final GestureTapCallback? onTap;
  final bool showMentions;
  final bool showHashtags;
  final Color? suggestionBackgroundColor;
  final Color? suggestionTextColor;
  final double maxSuggestionHeight;

  const SocialAutocompleteField({
    super.key,
    required this.controller,
    this.focusNode,
    this.decoration,
    this.style,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.enabled,
    this.autofocus = false,
    this.textDirection,
    this.scrollPadding,
    this.textCapitalization = TextCapitalization.none,
    this.expands = false,
    this.readOnly = false,
    this.onTap,
    this.showMentions = true,
    this.showHashtags = true,
    this.suggestionBackgroundColor,
    this.suggestionTextColor,
    this.maxSuggestionHeight = 220,
  });

  @override
  State<SocialAutocompleteField> createState() =>
      _SocialAutocompleteFieldState();
}

/// إدراج '#' أو '@' في موضع المؤشر مع التركيز على الحقل لفتح الاقتراحات
void _insertSymbolTrigger(
    TextEditingController controller, FocusNode focusNode, String symbol) {
  final text = controller.text;
  final sel = controller.selection;
  var offset = (sel.isValid && sel.extentOffset >= 0)
      ? sel.extentOffset.clamp(0, text.length).toInt()
      : text.length;
  var insert = symbol;
  if (offset > 0 && text[offset - 1] != ' ' && text[offset - 1] != '\n') {
    insert = ' $symbol';
  }
  final newText = text.replaceRange(offset, offset, insert);
  controller.text = newText;
  controller.selection =
      TextSelection.collapsed(offset: offset + insert.length);
  focusNode.requestFocus();
}

/// إدراج '#' في موضع المؤشر مع التركيز على الحقل لفتح اقتراحات الهاشتاق
void insertHashtagTrigger(
    TextEditingController controller, FocusNode focusNode) {
  _insertSymbolTrigger(controller, focusNode, '#');
}

/// إدراج '@' في موضع المؤشر مع التركيز على الحقل لفتح اقتراحات الإشارات
void insertMentionTrigger(
    TextEditingController controller, FocusNode focusNode) {
  _insertSymbolTrigger(controller, focusNode, '@');
}

class _SocialAutocompleteFieldState extends State<SocialAutocompleteField> {
  final FocusNode _internalFocusNode = FocusNode();
  OverlayEntry? _overlayEntry;
  Timer? _debounceTimer;

  bool _isLoading = false;
  List<SuggestionItem> _suggestions = const [];
  String? _activeSymbol; // '@' أو '#'
  String _query = '';
  int _tokenStart = -1;
  int _tokenEnd = -1;

  // حقل البحث داخل قائمة المنشن
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _lastTokenKey = '';

  // موقع آخر عرض للـ overlay (لتجنب إعادة إنشائه عند كل تحديث)
  Offset? _overlayOffset;
  Size? _overlaySize;

  FocusNode get _focusNode => widget.focusNode ?? _internalFocusNode;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
    _focusNode.addListener(_onFocusChanged);
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void didUpdateWidget(covariant SocialAutocompleteField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
    }
    if (oldWidget.focusNode != widget.focusNode) {
      _focusNode.removeListener(_onFocusChanged);
      _focusNode.addListener(_onFocusChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    _focusNode.removeListener(_onFocusChanged);
    _searchController.removeListener(_onSearchChanged);
    _debounceTimer?.cancel();
    _overlayEntry?.remove();
    _overlayEntry = null;
    _searchController.dispose();
    _searchFocusNode.dispose();
    if (widget.focusNode == null) {
      _internalFocusNode.dispose();
    }
    super.dispose();
  }

  void _onTextChanged() {
    widget.onChanged?.call(widget.controller.text);
    _updateTokenAndSuggestions();
  }

  void _onFocusChanged() {
    Future.microtask(() {
      if (!mounted) return;
      if (!_focusNode.hasFocus) return;
      if (_searchController.text.isNotEmpty) _searchController.clear();
      _updateTokenAndSuggestions();
    });
    // لا نُخفي القائمة عند فقدان التركيز: المستخدم قد يضغط على اقتراح
    // أو يُخفي الكيبورد — الإخفاء يتم بالضغط خارج القائمة فقط
  }

  void _onSearchChanged() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 250), _fetchSuggestions);
  }

  /// نص البحث الفعلي: ما يُكتب في حقل البحث داخل القائمة له الأولوية
  String get _effectiveQuery {
    if (_searchFocusNode.hasFocus) {
      final q = _searchController.text.trim();
      if (q.isNotEmpty) return q;
    }
    return _query;
  }

  /// مسح نص البحث عند انتقال المؤشر إلى توكن @/# جديد
  void _syncSearchWithToken() {
    final key = _activeSymbol == null
        ? ''
        : '$_activeSymbol|$_tokenStart|$_tokenEnd';
    if (key == _lastTokenKey) return;
    _lastTokenKey = key;
    if (_searchController.text.isNotEmpty) _searchController.clear();
  }

  static final RegExp _tokenCharRe = RegExp(
    r'[A-Za-z0-9_ء-ي٠-٩\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]',
  );

  void _computeActiveToken() {
    final text = widget.controller.text;
    int cursor = widget.controller.selection.extentOffset;
    if (cursor < 0 || cursor > text.length) cursor = text.length;

    int start = cursor;
    while (start > 0 && _tokenCharRe.hasMatch(text[start - 1])) {
      start--;
    }

    // الحالة 1: المؤشر داخل/بعد توكن يبدأ بـ @ أو #
    if (start > 0 &&
        (text[start - 1] == '@' || text[start - 1] == '#')) {
      final symbol = text[start - 1];
      final allowed = symbol == '@' ? widget.showMentions : widget.showHashtags;
      if (allowed) {
        _activeSymbol = symbol;
        _query = text.substring(start, cursor);
        _tokenStart = start - 1;
        _tokenEnd = cursor;
        return;
      }
    }

    // الحالة 2: المؤشر مباشرة بعد @ أو # بدون أحرف
    if (start == cursor &&
        cursor > 0 &&
        (text[cursor - 1] == '@' || text[cursor - 1] == '#')) {
      final symbol = text[cursor - 1];
      final allowed = symbol == '@' ? widget.showMentions : widget.showHashtags;
      if (allowed) {
        _activeSymbol = symbol;
        _query = '';
        _tokenStart = cursor - 1;
        _tokenEnd = cursor;
        return;
      }
    }

    _activeSymbol = null;
    _query = '';
    _tokenStart = -1;
    _tokenEnd = -1;
  }

  void _updateTokenAndSuggestions() {
    if (!mounted) return;
    _computeActiveToken();
    _syncSearchWithToken();

    if (_activeSymbol == null ||
        (!_focusNode.hasFocus && !_searchFocusNode.hasFocus)) {
      _hideOverlay();
      return;
    }

    // إعادة جلب الاقتراحات مع تأخير بسيط
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 250), _fetchSuggestions);
  }

  Future<void> _fetchSuggestions() async {
    if (!mounted || _activeSymbol == null) return;
    if (!_focusNode.hasFocus && !_searchFocusNode.hasFocus) return;
    final symbol = _activeSymbol!;
    final query = _effectiveQuery;

    setState(() => _isLoading = true);
    List<SuggestionItem> items;
    if (symbol == '@') {
      items = await SocialSuggestionService.searchUsers(query);
    } else {
      items = await SocialSuggestionService.getPopularHashtags(query);
    }

    if (!mounted) return;
    // تجاهل النتيجة إذا تغير النص أو الرمز أثناء الجلب
    if (_activeSymbol != symbol ||
        _effectiveQuery != query ||
        (!_focusNode.hasFocus && !_searchFocusNode.hasFocus)) {
      setState(() => _isLoading = false);
      return;
    }

    setState(() {
      _isLoading = false;
      _suggestions = items;
    });

    if (items.isEmpty) {
      // @ يعرض دائماً صندوق البحث داخل القائمة حتى بدون نتائج
      if (symbol == '@' || _searchFocusNode.hasFocus) {
        _showOverlay();
      } else {
        _hideOverlay();
      }
    } else {
      _showOverlay();
    }
  }

  void _removeOverlayEntry() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _showOverlay() {
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) return;

    final offset = renderObject.localToGlobal(Offset.zero);
    final fieldSize = renderObject.size;

    // إذا لم يتغير الموقع نعيد بناء الـ entry الموجود فقط للحفاظ على التركيز
    if (_overlayEntry != null &&
        _overlayOffset == offset &&
        _overlaySize == fieldSize) {
      _overlayEntry!.markNeedsBuild();
      return;
    }

    _overlayOffset = offset;
    _overlaySize = fieldSize;

    _removeOverlayEntry();
    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        final offset = _overlayOffset!;
        final fieldSize = _overlaySize!;
        final mq = MediaQuery.of(overlayContext);
        final screenHeight = mq.size.height;
        // المساحة المرئية الفعلية — على الويب/الموبايل الكيبورد يغطي أسفل الشاشة
        final visibleBottom = screenHeight - mq.viewInsets.bottom;
        const pad = 8.0;
        final spaceAbove = offset.dy - pad;
        final spaceBelow =
            visibleBottom - (offset.dy + fieldSize.height) - pad;
        // نعرض القائمة في الجهة التي فيها مساحة أكبر
        final showBelow = spaceBelow >= spaceAbove;
        final avail = showBelow ? spaceBelow : spaceAbove;
        final maxH = avail < widget.maxSuggestionHeight
            ? (avail > 0 ? avail : 0.0)
            : widget.maxSuggestionHeight;
        final card = _buildSuggestionCard(maxHeight: maxH);
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _hideOverlay,
                child: const SizedBox.expand(),
              ),
            ),
            if (showBelow)
              Positioned(
                left: offset.dx,
                top: offset.dy + fieldSize.height + 4,
                width: fieldSize.width,
                child: card,
              )
            else
              Positioned(
                left: offset.dx,
                bottom: screenHeight - offset.dy + 4,
                width: fieldSize.width,
                child: card,
              ),
          ],
        );
      },
    );
    Overlay.of(context).insert(_overlayEntry!);
  }

  Widget _buildSuggestionCard({double? maxHeight}) {
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: maxHeight ?? widget.maxSuggestionHeight,
        ),
        decoration: BoxDecoration(
          color: widget.suggestionBackgroundColor ??
              const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: _buildSuggestionsList(),
        ),
      ),
    );
  }

  void _hideOverlay() {
    _removeOverlayEntry();
    _overlayOffset = null;
    _overlaySize = null;
    if (_suggestions.isNotEmpty || _isLoading) {
      setState(() {
        _suggestions = const [];
        _isLoading = false;
      });
    }
  }

  Widget _buildMentionSearchField() {
    final baseColor = widget.suggestionTextColor ?? Colors.white;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: TextField(
        controller: _searchController,
        focusNode: _searchFocusNode,
        autofocus: true,
        textInputAction: TextInputAction.search,
        style: TextStyle(color: baseColor, fontSize: 14),
        decoration: InputDecoration(
          hintText: 'ابحث عن صديق...',
          hintStyle:
              TextStyle(color: baseColor.withValues(alpha: 0.4), fontSize: 13),
          prefixIcon: Icon(Icons.search,
              size: 18, color: baseColor.withValues(alpha: 0.6)),
          isDense: true,
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.08),
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(20),
            borderSide: BorderSide.none,
          ),
        ),
        onChanged: (_) => _onSearchChanged(),
      ),
    );
  }

  Widget _buildSuggestionsList() {
    final showSearch = _activeSymbol == '@';
    final headerCount = showSearch ? 1 : 0;

    if (_suggestions.isEmpty) {
      if (!showSearch) {
        return const SizedBox.shrink();
      }
      return ListView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        children: [
          _buildMentionSearchField(),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: Text(
                  'لا توجد نتائج',
                  style: TextStyle(color: Colors.white54, fontSize: 13),
                ),
              ),
            ),
        ],
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      itemCount: _suggestions.length + headerCount,
      separatorBuilder: (_, __) =>
          const Divider(height: 1, color: Colors.white10),
      itemBuilder: (context, index) {
        if (showSearch && index == 0) {
          return _buildMentionSearchField();
        }
        final item = _suggestions[index - headerCount];
        return InkWell(
          onTap: () => _onSuggestionTap(item),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                if (item.type == 'mention')
                  _buildMentionAvatar(item)
                else
                  const Icon(Icons.tag, color: Colors.blueAccent, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: widget.suggestionTextColor ?? Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (item.subtitle.isNotEmpty)
                        Text(
                          item.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: widget.suggestionTextColor?.withValues(alpha: 0.6) ??
                                Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                if (item.type == 'hashtag' && item.count != null)
                  Text(
                    '${item.count} منشور',
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMentionAvatar(SuggestionItem item) {
    final url = item.avatarUrl;
    final hasPic = url != null &&
        url.isNotEmpty &&
        (Uri.tryParse(url)?.host.isNotEmpty == true);
    return CircleAvatar(
      radius: 18,
      backgroundColor: Colors.black,
      backgroundImage: hasPic ? CachedNetworkImageProvider(url) : null,
      child: hasPic
          ? null
          : Text(
              item.title.isNotEmpty ? item.title[0] : '؟',
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
    );
  }

  void _onSuggestionTap(SuggestionItem item) {
    final text = widget.controller.text;
    if (_tokenStart < 0 || _tokenEnd < _tokenStart) {
      _hideOverlay();
      return;
    }

    final insertText = item.type == 'mention'
        ? '@${item.token} '
        : '#${item.token} ';

    final newText = text.replaceRange(_tokenStart, _tokenEnd, insertText);
    widget.controller.text = newText;
    widget.controller.selection = TextSelection.fromPosition(
      TextPosition(offset: _tokenStart + insertText.length),
    );

    _searchController.clear();
    _hideOverlay();
    widget.onChanged?.call(newText);
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return TextField(
            controller: widget.controller,
            focusNode: _focusNode,
            decoration: widget.decoration,
            style: widget.style,
            maxLines: widget.maxLines,
            minLines: widget.minLines,
            maxLength: widget.maxLength,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            enabled: widget.enabled,
            autofocus: widget.autofocus,
            textDirection: widget.textDirection,
            scrollPadding: widget.scrollPadding ??
                const EdgeInsets.only(bottom: 20),
            textCapitalization: widget.textCapitalization,
            expands: widget.expands,
            readOnly: widget.readOnly,
            onTap: widget.onTap,
        );
      },
    );
  }
}
