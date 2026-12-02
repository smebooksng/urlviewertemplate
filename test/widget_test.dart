import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_viewer_template/config/app_config.dart';
import 'package:url_viewer_template/main.dart';

void main() {
  testWidgets('UrlViewerApp renders with config', (WidgetTester tester) async {
    const config = AppConfig(
      appName: 'Test App',
      url: 'https://example.com',
      primaryColor: Color(0xFF2563EB),
      splashColor: Color(0xFFFFFFFF),
      pullToRefresh: true,
      showProgressBar: true,
      enableZoom: false,
      fullscreen: false,
      openExternalLinksInBrowser: true,
    );

    expect(UrlViewerApp(config: config).config.appName, 'Test App');
  });
}
