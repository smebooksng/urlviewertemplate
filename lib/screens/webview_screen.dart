import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';

class WebViewScreen extends StatefulWidget {
  final AppConfig config;

  const WebViewScreen({super.key, required this.config});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  InAppWebViewController? _webViewController;
  PullToRefreshController? _pullToRefreshController;

  double _progress = 0;
  bool _isLoading = true;
  bool _hasError = false;
  String _errorMessage = '';
  DateTime? _lastBackPressed;
  late final String _baseHost;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  @override
  void initState() {
    super.initState();
    _baseHost = Uri.tryParse(widget.config.url)?.host.toLowerCase() ?? '';

    if (widget.config.fullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }

    if (widget.config.pullToRefresh) {
      _pullToRefreshController = PullToRefreshController(
        settings: PullToRefreshSettings(
          color: widget.config.primaryColor,
        ),
        onRefresh: () async {
          if (defaultTargetPlatform == TargetPlatform.android) {
            await _webViewController?.reload();
          }
        },
      );
    }

    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online && _hasError) {
        _reloadPage();
      }
    });
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  void _reloadPage() {
    setState(() {
      _hasError = false;
      _errorMessage = '';
    });
    _webViewController?.reload();
  }

  Future<bool> _handleBackNavigation() async {
    if (_webViewController != null && await _webViewController!.canGoBack()) {
      await _webViewController!.goBack();
      return false;
    }

    final now = DateTime.now();
    if (_lastBackPressed == null ||
        now.difference(_lastBackPressed!) > const Duration(seconds: 2)) {
      _lastBackPressed = now;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Press back again to exit'),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return false;
    }
    return true;
  }

  bool _isInternalUrl(Uri uri) {
    if (_baseHost.isEmpty) return true;
    final host = uri.host.toLowerCase();
    return host == _baseHost || host.endsWith('.$_baseHost');
  }

  Future<void> _launchExternal(Uri uri) async {
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = widget.config.fullscreen ? 0.0 : MediaQuery.of(context).padding.top;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldExit = await _handleBackNavigation();
        if (shouldExit && mounted) {
          SystemNavigator.pop();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Column(
          children: [
            if (topPadding > 0)
              Container(
                height: topPadding,
                color: widget.config.primaryColor,
              ),
            if (widget.config.showProgressBar && _progress > 0 && _progress < 1.0)
              LinearProgressIndicator(
                value: _progress,
                minHeight: 3,
                backgroundColor: Colors.grey.shade200,
                valueColor: AlwaysStoppedAnimation<Color>(widget.config.primaryColor),
              ),
            Expanded(
              child: Stack(
                children: [
                  InAppWebView(
                    initialUrlRequest: URLRequest(url: WebUri(widget.config.url)),
                    pullToRefreshController: _pullToRefreshController,
                    initialSettings: InAppWebViewSettings(
                      javaScriptEnabled: true,
                      domStorageEnabled: true,
                      databaseEnabled: true,
                      cacheEnabled: true,
                      allowFileAccess: true,
                      allowContentAccess: true,
                      mediaPlaybackRequiresUserGesture: false,
                      supportZoom: widget.config.enableZoom,
                      builtInZoomControls: widget.config.enableZoom,
                      displayZoomControls: false,
                      useWideViewPort: true,
                      loadWithOverviewMode: true,
                      useShouldOverrideUrlLoading: true,
                    ),
                    onWebViewCreated: (controller) {
                      _webViewController = controller;
                    },
                    onLoadStart: (controller, url) {
                      if (mounted) {
                        setState(() {
                          _isLoading = true;
                          _hasError = false;
                        });
                      }
                    },
                    onProgressChanged: (controller, progress) {
                      if (progress == 100) {
                        _pullToRefreshController?.endRefreshing();
                      }
                      if (mounted) {
                        setState(() {
                          _progress = progress / 100.0;
                          if (progress >= 95) {
                            _isLoading = false;
                          }
                        });
                      }
                    },
                    onLoadStop: (controller, url) {
                      _pullToRefreshController?.endRefreshing();
                      if (mounted) {
                        setState(() {
                          _isLoading = false;
                        });
                      }
                    },
                    onReceivedError: (controller, request, error) {
                      _pullToRefreshController?.endRefreshing();
                      if (request.isForMainFrame ?? true) {
                        if (mounted) {
                          setState(() {
                            _isLoading = false;
                            _hasError = true;
                            _errorMessage = error.description;
                          });
                        }
                      }
                    },
                    onPermissionRequest: (controller, request) async {
                      return PermissionResponse(
                        resources: request.resources,
                        action: PermissionResponseAction.GRANT,
                      );
                    },
                    shouldOverrideUrlLoading: (controller, navigationAction) async {
                      final uri = navigationAction.request.url;
                      if (uri == null) return NavigationActionPolicy.ALLOW;

                      final scheme = uri.scheme.toLowerCase();
                      if (scheme != 'http' && scheme != 'https') {
                        await _launchExternal(uri);
                        return NavigationActionPolicy.CANCEL;
                      }

                      if (widget.config.openExternalLinksInBrowser &&
                          !_isInternalUrl(uri) &&
                          navigationAction.isForMainFrame) {
                        await _launchExternal(uri);
                        return NavigationActionPolicy.CANCEL;
                      }

                      if (navigationAction.isForMainFrame && mounted) {
                        setState(() {
                          _isLoading = true;
                        });
                      }

                      return NavigationActionPolicy.ALLOW;
                    },
                    onDownloadStartRequest: (controller, downloadStartRequest) async {
                      await _launchExternal(downloadStartRequest.url);
                    },
                  ),
                  if (widget.config.showProgressBar && _isLoading && !_hasError)
                    _buildLoadingOverlay(),
                  if (_hasError) _buildErrorOverlay(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorOverlay() {
    return Container(
      color: Colors.white,
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.wifi_off_rounded,
            size: 72,
            color: widget.config.primaryColor.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 16),
          Text(
            'Unable to load ${widget.config.appName}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _errorMessage.isNotEmpty
                ? _errorMessage
                : 'Please check your internet connection and try again.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _reloadPage,
            icon: const Icon(Icons.refresh),
            label: const Text('Try Again'),
            style: ElevatedButton.styleFrom(
              backgroundColor: widget.config.primaryColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingOverlay() {
    return IgnorePointer(
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.10),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 34,
                height: 34,
                child: CircularProgressIndicator(
                  strokeWidth: 3.2,
                  valueColor: AlwaysStoppedAnimation<Color>(widget.config.primaryColor),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Loading...',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF475569),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
