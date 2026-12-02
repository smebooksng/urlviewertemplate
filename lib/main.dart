import 'package:flutter/material.dart';
import 'config/app_config.dart';
import 'screens/webview_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = await AppConfig.load();
  runApp(UrlViewerApp(config: config));
}

class UrlViewerApp extends StatelessWidget {
  final AppConfig config;

  const UrlViewerApp({super.key, required this.config});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: config.appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: config.primaryColor),
        useMaterial3: true,
      ),
      home: WebViewScreen(config: config),
    );
  }
}
