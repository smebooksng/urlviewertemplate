import 'dart:convert';
import 'dart:io';

/// Configures the Flutter template from a build config JSON file before building APK.
/// Usage: dart run tool/configure_app.dart path/to/build_config.json
void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('Usage: dart run tool/configure_app.dart <config.json>');
    exit(1);
  }

  final inputFile = File(args[0]);
  if (!inputFile.existsSync()) {
    stderr.writeln('Config file not found: ${args[0]}');
    exit(1);
  }

  final data = jsonDecode(inputFile.readAsStringSync()) as Map<String, dynamic>;

  final appName = (data['app_name'] as String? ?? 'Web App').trim();
  final packageId = (data['package_id'] as String? ?? 'com.appfactory.webapp').trim();
  final versionName = (data['version_name'] as String? ?? '1.0.0').trim();
  final versionCode = (data['version_code'] as num? ?? 1).toInt();
  final url = (data['url'] as String? ?? 'https://example.com').trim();
  final primaryColor = (data['primary_color'] as String? ?? '#2563EB').trim();
  final splashColor = (data['splash_color'] as String? ?? '#FFFFFF').trim();

  // 1. Write assets/config.json
  final runtimeConfig = {
    'appName': appName,
    'url': url,
    'primaryColor': primaryColor,
    'splashColor': splashColor,
    'pullToRefresh': data['pull_to_refresh'] as bool? ?? true,
    'showProgressBar': data['show_progress_bar'] as bool? ?? true,
    'enableZoom': data['enable_zoom'] as bool? ?? false,
    'fullscreen': data['fullscreen'] as bool? ?? false,
    'openExternalLinksInBrowser': data['open_external_links_in_browser'] as bool? ?? true,
  };
  File('assets/config.json').writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(runtimeConfig),
  );
  stdout.writeln('Updated assets/config.json');

  // 2. Update android:label in AndroidManifest.xml
  final manifestFile = File('android/app/src/main/AndroidManifest.xml');
  var manifest = manifestFile.readAsStringSync();
  final escapedName = _escapeXml(appName);
  manifest = manifest.replaceFirst(
    RegExp(r'android:label="[^"]*"'),
    'android:label="$escapedName"',
  );
  manifestFile.writeAsStringSync(manifest);
  stdout.writeln('Updated AndroidManifest.xml label -> $appName');

  // 3. Update applicationId in android/app/build.gradle
  final gradleFile = File('android/app/build.gradle');
  var gradle = gradleFile.readAsStringSync();
  gradle = gradle.replaceFirst(
    RegExp(r'applicationId\s*=\s*"[^"]*"'),
    'applicationId = "$packageId"',
  );
  gradleFile.writeAsStringSync(gradle);
  stdout.writeln('Updated build.gradle applicationId -> $packageId');

  // 4. Update version in pubspec.yaml
  final pubspecFile = File('pubspec.yaml');
  var pubspec = pubspecFile.readAsStringSync();
  pubspec = pubspec.replaceFirst(
    RegExp(r'^version:\s*.*$', multiLine: true),
    'version: $versionName+$versionCode',
  );
  pubspecFile.writeAsStringSync(pubspec);
  stdout.writeln('Updated pubspec.yaml version -> $versionName+$versionCode');

  // 5. Write flutter_launcher_icons.yaml
  final iconsYaml = '''
flutter_launcher_icons:
  android: true
  ios: false
  image_path: "assets/icon.png"
  adaptive_icon_background: "$splashColor"
  adaptive_icon_foreground: "assets/icon.png"
''';
  File('flutter_launcher_icons.yaml').writeAsStringSync(iconsYaml);
  stdout.writeln('Generated flutter_launcher_icons.yaml');

  // 6. Write flutter_native_splash.yaml
  final splashYaml = '''
flutter_native_splash:
  color: "$splashColor"
  image: "assets/icon.png"
  android_12:
    image: "assets/icon.png"
    color: "$splashColor"
  ios: false
''';
  File('flutter_native_splash.yaml').writeAsStringSync(splashYaml);
  stdout.writeln('Generated flutter_native_splash.yaml');
}

String _escapeXml(String input) {
  return input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}
