import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:openvpn_flutter/openvpn_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'portal.dart';
import 'servers.dart';

/// يدير محرّك OpenVPN، السيرفرات، الاتصال التلقائي وإعادة الاتصال.
class VpnController extends ChangeNotifier {
  VpnController._();
  static final VpnController instance = VpnController._();

  static const MethodChannel _native = MethodChannel('bilaquyud/native');

  OpenVPN? _engine;
  SharedPreferences? _prefs;
  StreamSubscription<List<ConnectivityResult>>? _networkSub;
  Timer? _ticker;
  Timer? _retryTimer;

  VPNStage stage = VPNStage.disconnected;
  String stageRaw = 'disconnected';
  VpnStatus? traffic;
  DateTime? connectedSince;

  List<VpnServer> servers = <VpnServer>[];
  List<VpnServer> customServers = <VpnServer>[];
  VpnServer? current;

  final List<String> logs = <String>[];

  bool loadingServers = false;
  bool connecting = false;
  String? lastError;

  bool autoConnect = true;
  bool autoSwitch = true;
  bool wifiOnly = false;
  bool autoOpenPortal = true;
  String preferredHost = '';

  PortalCheck? portalState;
  bool get captive => portalState?.captive ?? false;

  int _retries = 0;
  bool _userStopped = false;

  bool get isConnected => stage.isConnected;
  bool get isBusy =>
      connecting || (!stage.isConnected && !stage.isDisconnected);
  List<VpnServer> get allServers => <VpnServer>[...customServers, ...servers];
  Duration get elapsed =>
      connectedSince == null ? Duration.zero : DateTime.now().difference(connectedSince!);

  // ---------------------------------------------------------------- lifecycle

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    autoConnect = _prefs?.getBool('autoConnect') ?? true;
    autoSwitch = _prefs?.getBool('autoSwitch') ?? true;
    wifiOnly = _prefs?.getBool('wifiOnly') ?? false;
    autoOpenPortal = _prefs?.getBool('autoOpenPortal') ?? true;
    preferredHost = _prefs?.getString('preferredHost') ?? '';
    _loadCustomServers();

    try {
      _engine = OpenVPN(
        onVpnStageChanged: _onStage,
        onVpnStatusChanged: (VpnStatus? status) {
          traffic = status;
          notifyListeners();
        },
      );
      await _engine!.initialize(
        groupIdentifier: 'group.com.bilaquyud.vpn',
        providerBundleIdentifier: 'com.bilaquyud.vpn.VPNExtension',
        localizedDescription: 'بلا قيود VPN',
        lastStage: (VPNStage s) {
          stage = s;
          notifyListeners();
        },
        lastStatus: (VpnStatus s) {
          traffic = s;
          notifyListeners();
        },
      );
    } catch (_) {
      lastError = 'تعذّر تشغيل محرّك VPN على هذا الجهاز';
      _addLog('engine init failed');
    }

    _watchNetwork();
    notifyListeners();
  }

  void _watchNetwork() {
    _networkSub?.cancel();
    _networkSub = Connectivity().onConnectivityChanged.listen(
      (List<ConnectivityResult> results) async {
        final available =
            results.any((ConnectivityResult r) => r != ConnectivityResult.none);
        if (!available) {
          _addLog('انقطع الاتصال بالشبكة');
          return;
        }
        final wifi = results.contains(ConnectivityResult.wifi) ||
            results.contains(ConnectivityResult.ethernet);
        _addLog('شبكة جديدة: ${results.map((ConnectivityResult r) => r.name).join('+')}');
        await refreshPortal();
        if (autoConnect && !isConnected && !isBusy && !_userStopped) {
          if (!wifiOnly || wifi) {
            await bootstrapAuto();
          }
        }
      },
    );
  }

  // -------------------------------------------------------------- connection

  void _onStage(VPNStage s, String raw) {
    stage = s;
    stageRaw = raw;
    _addLog(raw);

    if (s.isConnected) {
      connecting = false;
      _retries = 0;
      lastError = null;
      connectedSince = DateTime.now();
      _startTicker();
    } else {
      _stopTicker();
      connectedSince = null;
      if (s.isDisconnected) connecting = false;
    }

    final failed = raw == 'error' || raw == 'auth_failed';
    if (failed && autoSwitch && !_userStopped) {
      _scheduleRetry();
    }
    if (raw == 'denied') {
      lastError = 'تم رفض إذن VPN — أعد المحاولة واختر "موافق"';
    } else if (raw == 'auth_failed') {
      lastError = 'رفض السيرفر بيانات الدخول، جاري تجربة سيرفر آخر';
    } else if (failed) {
      lastError = 'انقطع الاتصال، جاري إعادة المحاولة';
    }
    notifyListeners();
  }

  Future<bool> connectTo(VpnServer server) async {
    final engine = _engine;
    if (engine == null) {
      lastError = 'محرّك VPN غير مهيأ';
      notifyListeners();
      return false;
    }
    _userStopped = false;
    _retryTimer?.cancel();
    connecting = true;
    lastError = null;
    current = server;
    notifyListeners();

    try {
      final started = await engine.connect(
        server.config,
        server.displayName,
        username: server.custom ? null : 'vpn',
        password: server.custom ? null : 'vpn',
      );
      if (!started) {
        connecting = false;
        lastError = 'لم يتم منح إذن VPN';
        notifyListeners();
        return false;
      }
      preferredHost = server.hostName;
      await _prefs?.setString('preferredHost', server.hostName);
      return true;
    } on PlatformException catch (e) {
      connecting = false;
      lastError = e.message ?? e.code;
      _addLog('${e.code}: ${e.message}');
      notifyListeners();
      return false;
    } catch (e) {
      connecting = false;
      lastError = 'فشل الاتصال بالسيرفر';
      _addLog('connect failed: $e');
      notifyListeners();
      return false;
    }
  }

  Future<void> disconnect() async {
    _userStopped = true;
    _retryTimer?.cancel();
    _retries = 0;
    try {
      await _engine?.disconnect();
    } catch (_) {}
    connecting = false;
    notifyListeners();
  }

  void _scheduleRetry() {
    if (_retries >= 3) {
      lastError = 'تعذّر الاتصال بعد عدّة محاولات، جرّب سيرفراً آخر';
      notifyListeners();
      return;
    }
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(milliseconds: 2500), () async {
      _retries++;
      final next = _nextServer();
      if (next != null) {
        await connectTo(next);
      }
    });
  }

  VpnServer? _nextServer() {
    final pool = allServers;
    if (pool.isEmpty) return null;
    if (current == null) return pool.first;
    final index = pool.indexWhere((VpnServer s) => s.hostName == current!.hostName);
    if (index < 0) return pool.first;
    return pool[(index + 1) % pool.length];
  }

  // ---------------------------------------------------------------- servers

  Future<void> loadServers() async {
    if (loadingServers) return;
    loadingServers = true;
    notifyListeners();
    try {
      final list = await fetchVpnGateServers();
      if (list.isNotEmpty) {
        servers = list;
        lastError = null;
        _addLog('تم تحميل ${list.length} سيرفر');
      } else if (servers.isEmpty) {
        lastError = 'لا توجد سيرفرات متاحة الآن، حدّث القائمة';
      }
    } catch (e) {
      _addLog('servers error: $e');
      if (servers.isEmpty) {
        lastError = 'تعذّر تحميل قائمة السيرفرات، تحقّق من الإنترنت';
      }
    } finally {
      loadingServers = false;
      notifyListeners();
    }
  }

  Future<VpnServer?> pickBestServer() async {
    if (allServers.isEmpty) {
      await loadServers();
    }
    if (allServers.isEmpty) return null;
    if (preferredHost.isNotEmpty) {
      final match = allServers.where((VpnServer s) => s.hostName == preferredHost);
      if (match.isNotEmpty) return match.first;
    }
    return allServers.first;
  }

  /// اتصال تلقائي عند فتح التطبيق أو عند دخول شبكة جديدة.
  Future<void> bootstrapAuto() async {
    if (!autoConnect || isConnected || isBusy) return;
    if (wifiOnly) {
      final results = await Connectivity().checkConnectivity();
      final wifi = results.contains(ConnectivityResult.wifi) ||
          results.contains(ConnectivityResult.ethernet);
      if (!wifi) return;
    }
    final server = current ?? await pickBestServer();
    if (server != null) {
      await connectTo(server);
    }
  }

  // ------------------------------------------------------------------ portal

  /// يفحص هل الشبكة الحالية محجوبة ببوابة دفع/تسجيل.
  Future<void> refreshPortal() async {
    try {
      portalState = await Portal.check();
      if (autoOpenPortal &&
          (portalState?.captive ?? false) &&
          (portalState?.portalUrl ?? '').isNotEmpty) {
        _addLog('بوابة شبكة: ${portalState!.portalUrl}');
      }
    } catch (_) {
      // تجاهل
    }
    notifyListeners();
  }

  Future<void> setAutoOpenPortal(bool value) async {
    autoOpenPortal = value;
    await _prefs?.setBool('autoOpenPortal', value);
    notifyListeners();
  }

  // ------------------------------------------------------------- preferences

  Future<void> setAutoConnect(bool value) async {
    autoConnect = value;
    await _prefs?.setBool('autoConnect', value);
    notifyListeners();
    if (value && !isConnected && !isBusy) bootstrapAuto();
  }

  Future<void> setAutoSwitch(bool value) async {
    autoSwitch = value;
    await _prefs?.setBool('autoSwitch', value);
    notifyListeners();
  }

  Future<void> setWifiOnly(bool value) async {
    wifiOnly = value;
    await _prefs?.setBool('wifiOnly', value);
    notifyListeners();
  }

  // ----------------------------------------------------------- custom configs

  void _loadCustomServers() {
    final raw = _prefs?.getString('customProfiles');
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      customServers = decoded
          .whereType<Map<String, dynamic>>()
          .map((Map<String, dynamic> e) => VpnServer.custom(
                name: e['name']?.toString() ?? 'سيرفري',
                config: e['config']?.toString() ?? '',
              ))
          .where((VpnServer s) => s.config.trim().isNotEmpty)
          .toList();
    } catch (_) {}
  }

  Future<void> addCustomServer(String name, String config) async {
    customServers.insert(0, VpnServer.custom(name: name, config: config));
    await _saveCustomServers();
    notifyListeners();
  }

  Future<void> removeCustomServer(VpnServer server) async {
    customServers.removeWhere((VpnServer s) => s.hostName == server.hostName);
    await _saveCustomServers();
    notifyListeners();
  }

  Future<void> _saveCustomServers() async {
    final raw = jsonEncode(
      customServers.map((VpnServer s) => s.toJson()).toList(),
    );
    await _prefs?.setString('customProfiles', raw);
  }

  // --------------------------------------------------------------- native/ui

  Future<void> openSystemVpnSettings() async {
    try {
      await _native.invokeMethod<void>('openVpnSettings');
    } catch (_) {}
  }

  Future<void> askNotificationPermission() async {
    try {
      await _native.invokeMethod<void>('requestNotifications');
    } catch (_) {}
  }

  void clearLogs() {
    logs.clear();
    notifyListeners();
  }

  void _addLog(String line) {
    final stamp = DateTime.now();
    final mm = stamp.minute.toString().padLeft(2, '0');
    final ss = stamp.second.toString().padLeft(2, '0');
    logs.add('${stamp.hour}:$mm:$ss  $line');
    if (logs.length > 80) logs.removeAt(0);
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (connectedSince != null) notifyListeners();
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _retryTimer?.cancel();
    _networkSub?.cancel();
    super.dispose();
  }
}
