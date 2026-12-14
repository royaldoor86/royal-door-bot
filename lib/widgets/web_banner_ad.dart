import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Web Banner AdSense Widget
/// Shows AdSense banner ads on web platform only
class WebBannerAd extends StatefulWidget {
  const WebBannerAd({super.key});

  @override
  State<WebBannerAd> createState() => _WebBannerAdState();
}

class _WebBannerAdState extends State<WebBannerAd> {
  late final WebViewController _controller;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) => setState(() => _isLoading = true),
          onPageFinished: (_) => setState(() => _isLoading = false),
        ),
      )
      ..loadHtmlString(_getAdHtml());
  }

  String _getAdHtml() {
    return '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <style>
    body {
      margin: 0;
      padding: 0;
      overflow: hidden;
    }
    .ad-container {
      width: 100%;
      min-height: 90px;
      display: flex;
      justify-content: center;
      align-items: center;
    }
  </style>
</head>
<body>
  <div class="ad-container">
    <script async src="https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=ca-pub-7127566022528603"
         crossorigin="anonymous"></script>
    <!-- BannerWeb -->
    <ins class="adsbygoogle"
         style="display:block"
         data-ad-client="ca-pub-7127566022528603"
         data-ad-slot="7345453147"
         data-ad-format="auto"
         data-full-width-responsive="true"></ins>
    <script>
         (adsbygoogle = window.adsbygoogle || []).push({});
    </script>
  </div>
</body>
</html>
    ''';
  }

  @override
  Widget build(BuildContext context) {
    // Only show on web platform
    if (!kIsWeb) {
      return const SizedBox.shrink();
    }

    return Container(
      constraints: const BoxConstraints(
        minHeight: 90,
        maxHeight: 250,
      ),
      child: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_isLoading)
            const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
    );
  }
}

/// Shows Web Banner Ad in a dialog
Future<void> showWebBannerAdDialog(BuildContext context) async {
  if (!kIsWeb) return;

  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      title: const Text('إعلان'),
      content: const SizedBox(
        width: 300,
        height: 150,
        child: WebBannerAd(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    ),
  );
}
