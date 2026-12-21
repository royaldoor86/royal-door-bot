import 'dart:async';

import 'package:flutter/material.dart';

/// بديل لـ [StreamBuilder] لا يسبب وميضاً عند إعادة بناء الصفحة.
///
/// المشكلة الأصلية: الكود ينشئ `.snapshots()` جديداً داخل `build()` في كل
/// مرة، فيرى `StreamBuilder` نسخة stream مختلفة ويعيد الاشتراك من الصفر —
/// فيعود الـ snapshot إلى `waiting` وتظهر شاشة تحميل بدل المحتوى (ومضة)
/// ثم يرجع المحتوى. يحدث هذا عند أي rebuild للصفحة (مثل تحديث
/// lastSeen/watch_minutes في وثيقة المستخدم كل ~دقيقة).
///
/// هذا الويدجت يحتفظ بآخر بيانات عند تغيّر الـ stream ويكمل عرضها أثناء
/// إعادة الاشتراك، فلا تختفي المحتويات ولا تظهر ومضة — البيانات الجديدة
/// تحل محلها فور وصولها.
class StableStreamBuilder<T> extends StatefulWidget {
  const StableStreamBuilder({
    super.key,
    required this.stream,
    required this.builder,
  });

  final Stream<T>? stream;
  final Widget Function(BuildContext context, AsyncSnapshot<T> snapshot)
      builder;

  @override
  State<StableStreamBuilder<T>> createState() =>
      _StableStreamBuilderState<T>();
}

class _StableStreamBuilderState<T> extends State<StableStreamBuilder<T>> {
  StreamSubscription<T>? _subscription;
  AsyncSnapshot<T> _snapshot = AsyncSnapshot<T>.nothing();
  T? _lastData;
  bool _hasData = false;
  Object? _lastError;
  StackTrace? _lastErrorStack;

  @override
  void initState() {
    super.initState();
    _subscribe(widget.stream);
  }

  @override
  void didUpdateWidget(StableStreamBuilder<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.stream != oldWidget.stream) {
      _subscribe(widget.stream);
    }
  }

  void _subscribe(Stream<T>? stream) {
    _subscription?.cancel();
    _subscription = null;

    if (stream == null) {
      _emit(AsyncSnapshot<T>.nothing());
      return;
    }

    // عند إعادة الاشتراك مع وجود بيانات سابقة: نبلّغ الحالة كـ active
    // بالبيانات القديمة بدل waiting — فيبقى المحتوى ظاهراً بدون ومضة.
    // (البناة التي تفحص connectionState == waiting أولاً لن ترى loading
    // ما دامت لدينا بيانات للعرض).
    if (_hasData) {
      _emit(AsyncSnapshot<T>.withData(
          ConnectionState.active, _lastData as T));
    } else if (_lastError != null) {
      _emit(AsyncSnapshot<T>.withError(ConnectionState.active, _lastError!,
          _lastErrorStack ?? StackTrace.empty));
    } else {
      _emit(AsyncSnapshot<T>.waiting());
    }

    _subscription = stream.listen(
      (data) {
        _lastData = data;
        _hasData = true;
        _lastError = null;
        _emit(AsyncSnapshot<T>.withData(
            ConnectionState.active, data));
      },
      onError: (Object error, StackTrace stackTrace) {
        _lastError = error;
        _lastErrorStack = stackTrace;
        _emit(AsyncSnapshot<T>.withError(
            ConnectionState.active, error, stackTrace));
      },
      onDone: () {
        if (_hasData) {
          _emit(AsyncSnapshot<T>.withData(
              ConnectionState.done, _lastData as T));
        } else {
          _emit(AsyncSnapshot<T>.nothing());
        }
      },
      cancelOnError: false,
    );
  }

  void _emit(AsyncSnapshot<T> next) {
    if (mounted) setState(() => _snapshot = next);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _snapshot);
}
