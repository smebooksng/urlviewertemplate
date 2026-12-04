import 'dart:async';
import 'dart:collection';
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
  bool _isPageNavigating = true;
  bool _hasError = false;
  String _errorMessage = '';
  DateTime? _lastBackPressed;
  late final String _baseHost;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _loadingSafetyTimer;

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
    _loadingSafetyTimer?.cancel();
    _connectivitySub?.cancel();
    super.dispose();
  }

  void _setLoading(bool loading) {
    _loadingSafetyTimer?.cancel();
    if (loading) {
      _loadingSafetyTimer = Timer(const Duration(seconds: 12), () {
        if (mounted && _isLoading) {
          setState(() => _isLoading = false);
        }
      });
    }
    if (mounted && _isLoading != loading) {
      setState(() => _isLoading = loading);
    }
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
                    initialUserScripts: UnmodifiableListView<UserScript>([
                      UserScript(
                        source: _interactiveBridgeScript,
                        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
                      ),
                    ]),
                    initialSettings: InAppWebViewSettings(
                      javaScriptEnabled: true,
                      domStorageEnabled: true,
                      databaseEnabled: true,
                      cacheEnabled: true,
                      allowFileAccess: true,
                      allowContentAccess: true,
                      mixedContentMode: MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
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
                      controller.addJavaScriptHandler(
                        handlerName: 'appLoading',
                        callback: (args) {
                          final loading = args.isNotEmpty && args[0] == true;
                          if (loading) {
                            _setLoading(true);
                          } else if (!_isPageNavigating) {
                            _setLoading(false);
                          }
                          return null;
                        },
                      );
                    },
                    onLoadStart: (controller, url) {
                      _isPageNavigating = true;
                      _setLoading(true);
                      if (mounted && _hasError) {
                        setState(() => _hasError = false);
                      }
                    },
                    onProgressChanged: (controller, progress) {
                      if (progress == 100) {
                        _pullToRefreshController?.endRefreshing();
                        if (!_isPageNavigating) {
                          _setLoading(false);
                        }
                      }
                      if (mounted) {
                        setState(() {
                          _progress = progress / 100.0;
                        });
                      }
                    },
                    onLoadStop: (controller, url) {
                      _isPageNavigating = false;
                      _pullToRefreshController?.endRefreshing();
                      _setLoading(false);
                    },
                    onReceivedError: (controller, request, error) {
                      _pullToRefreshController?.endRefreshing();
                      if (request.isForMainFrame ?? true) {
                        _isPageNavigating = false;
                        _setLoading(false);
                        if (mounted) {
                          setState(() {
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

                      if (navigationAction.isForMainFrame) {
                        _isPageNavigating = true;
                        _setLoading(true);
                      }

                      return NavigationActionPolicy.ALLOW;
                    },
                    onDownloadStartRequest: (controller, downloadStartRequest) async {
                      await _launchExternal(downloadStartRequest.url);
                    },
                  ),
                  if (_isLoading && !_hasError)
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
      child: Container(
        color: Colors.black.withValues(alpha: 0.16),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 36,
                  height: 36,
                  child: CircularProgressIndicator(
                    strokeWidth: 3.5,
                    valueColor: AlwaysStoppedAnimation<Color>(widget.config.primaryColor),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Loading...',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const String _interactiveBridgeScript = r'''
(function() {
  if (window.__afBridgeInstalled) return;
  window.__afBridgeInstalled = true;

  function notifyLoading(state) {
    try {
      if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
        window.flutter_inappwebview.callHandler('appLoading', !!state);
      }
    } catch (e) {}
  }

  // Fix Android WebView background-attachment: fixed rendering bug
  function fixFixedBackgrounds() {
    ['html', 'body'].forEach(function(sel) {
      var el = document.querySelector(sel);
      if (el) {
        var cs = window.getComputedStyle(el);
        if (cs.backgroundAttachment === 'fixed') {
          el.style.setProperty('background-attachment', 'scroll', 'important');
        }
      }
    });
  }
  fixFixedBackgrounds();

  // Show spinner immediately on form submit (e.g. Login)
  document.addEventListener('submit', function() {
    notifyLoading(true);
  }, true);

  // Show spinner immediately on link or submit button tap
  document.addEventListener('click', function(e) {
    var target = e.target;
    if (!target || !target.closest) return;

    var link = target.closest('a[href]');
    if (link) {
      var href = (link.getAttribute('href') || '').trim();
      var targetAttr = (link.getAttribute('target') || '').trim();
      if (href && href !== '#' && !href.startsWith('#') &&
          !href.toLowerCase().startsWith('javascript:') &&
          targetAttr !== '_blank' && !link.hasAttribute('download')) {
        notifyLoading(true);
      }
      return;
    }

    var btn = target.closest('button[type="submit"], input[type="submit"]');
    if (btn && !btn.disabled) {
      notifyLoading(true);
    }
  }, true);

  window.addEventListener('beforeunload', function() {
    notifyLoading(true);
  });

  // Track active AJAX / fetch requests (for SPAs / dynamic buttons)
  var activeRequests = 0;
  var showTimer = null;

  function reqStart() {
    activeRequests++;
    if (activeRequests === 1) {
      clearTimeout(showTimer);
      showTimer = setTimeout(function() {
        if (activeRequests > 0) notifyLoading(true);
      }, 150);
    }
  }

  function reqEnd() {
    activeRequests = Math.max(0, activeRequests - 1);
    if (activeRequests === 0) {
      clearTimeout(showTimer);
      notifyLoading(false);
    }
  }

  if (window.fetch) {
    var origFetch = window.fetch;
    window.fetch = function() {
      reqStart();
      return origFetch.apply(this, arguments).then(
        function(res) { reqEnd(); return res; },
        function(err) { reqEnd(); throw err; }
      );
    };
  }

  if (window.XMLHttpRequest) {
    var origSend = XMLHttpRequest.prototype.send;
    XMLHttpRequest.prototype.send = function() {
      reqStart();
      this.addEventListener('loadend', reqEnd, { once: true });
      return origSend.apply(this, arguments);
    };
  }
})();
''';
}
