import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppConfig {
  final String appName;
  final String url;
  final Color primaryColor;
  final Color splashColor;
  final bool pullToRefresh;
  final bool showProgressBar;
  final bool enableZoom;
  final bool fullscreen;
  final bool openExternalLinksInBrowser;

  const AppConfig({
    required this.appName,
    required this.url,
    required this.primaryColor,
    required this.splashColor,
    required this.pullToRefresh,
    required this.showProgressBar,
    required this.enableZoom,
    required this.fullscreen,
    required this.openExternalLinksInBrowser,
  });

  static Future<AppConfig> load() async {
    final raw = await rootBundle.loadString('assets/config.json');
    final map = jsonDecode(raw) as Map<String, dynamic>;

    return AppConfig(
      appName: (map['appName'] as String?)?.trim().isNotEmpty == true
          ? map['appName'] as String
          : 'Web App',
      url: (map['url'] as String?)?.trim().isNotEmpty == true
          ? map['url'] as String
          : 'https://example.com',
      primaryColor: _parseHexColor(map['primaryColor'] as String?, const Color(0xFF2563EB)),
      splashColor: _parseHexColor(map['splashColor'] as String?, Colors.white),
      pullToRefresh: map['pullToRefresh'] as bool? ?? true,
      showProgressBar: map['showProgressBar'] as bool? ?? true,
      enableZoom: map['enableZoom'] as bool? ?? false,
      fullscreen: map['fullscreen'] as bool? ?? false,
      openExternalLinksInBrowser: map['openExternalLinksInBrowser'] as bool? ?? true,
    );
  }

  static Color _parseHexColor(String? hex, Color fallback) {
    if (hex == null || hex.isEmpty) return fallback;
    final cleaned = hex.replaceFirst('#', '').trim();
    if (cleaned.length == 6) {
      final value = int.tryParse('FF$cleaned', radix: 16);
      if (value != null) return Color(value);
    } else if (cleaned.length == 8) {
      final value = int.tryParse(cleaned, radix: 16);
      if (value != null) return Color(value);
    }
    return fallback;
  }
}
