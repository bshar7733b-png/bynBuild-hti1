import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/portal_screen.dart';
import 'screens/servers_screen.dart';
import 'screens/settings_screen.dart';
import 'ui.dart';
import 'vpn_controller.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  await VpnController.instance.init();
  runApp(const VpnApp());
}

class VpnApp extends StatelessWidget {
  const VpnApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'بلا قيود VPN',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ar'),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  final VpnController c = VpnController.instance;
  late final AnimationController _pulse;
  Timer? _bootTimer;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
    c.addListener(_refresh);
    _bootTimer = Timer(const Duration(milliseconds: 1500), c.bootstrapAuto);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      c.askNotificationPermission();
      if (c.servers.isEmpty) c.loadServers();
    });
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _bootTimer?.cancel();
    c.removeListener(_refresh);
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (c.isConnected) {
      await c.disconnect();
      return;
    }
    if (c.isBusy) {
      await c.disconnect();
      return;
    }
    final server = c.current ?? await c.pickBestServer();
    if (server == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا يوجد سيرفر متاح — حدّث القائمة أو استورد ملف .ovpn'),
        ),
      );
      return;
    }
    await c.connectTo(server);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFF0A1730), Color(0xFF04070F)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
            child: Column(
              children: <Widget>[
                _header(),
                const SizedBox(height: 4),
                _power(),
                const SizedBox(height: 4),
                _statusText(),
                const SizedBox(height: 18),
                _stats(),
                const SizedBox(height: 14),
                _serverCard(),
                const SizedBox(height: 14),
                if (c.portalState?.captive ?? false) ...<Widget>[
                  _portalBanner(),
                  const SizedBox(height: 14),
                ],
                _actions(),
                if (c.lastError != null) ...<Widget>[
                  const SizedBox(height: 14),
                  _errorBox(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: <Widget>[
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: <Color>[kAccent, kViolet],
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.shield_rounded, color: Color(0xFF06121F)),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'بلا قيود VPN',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              Text(
                'اتصال تلقائي بلا حدود',
                style: TextStyle(fontSize: 11, color: Colors.white54),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const SettingsScreen(),
            ),
          ),
          icon: const Icon(Icons.settings_outlined),
          color: Colors.white70,
        ),
      ],
    );
  }

  Widget _power() {
    final bool connected = c.isConnected;
    final Color accent = connected ? kAccent : kViolet;
    final String label = connected
        ? 'متصل'
        : (c.isBusy ? 'جاري الاتصال…' : 'غير متصل');

    return GestureDetector(
      onTap: _toggle,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (BuildContext context, Widget? _) {
          return SizedBox(
            height: 250,
            child: Center(
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  for (int i = 0; i < 3; i++)
                    _ring(i, accent, connected),
                  Container(
                    width: 172,
                    height: 172,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: connected
                            ? const <Color>[Color(0xFF19C7A9), Color(0xFF0A5F6E)]
                            : const <Color>[Color(0xFF3B2E7A), Color(0xFF121A3C)],
                      ),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.14),
                      ),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: accent.withOpacity(connected ? 0.45 : 0.18),
                          blurRadius: 42,
                          spreadRadius: 3,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          Icons.power_settings_new_rounded,
                          size: 56,
                          color: connected ? Colors.white : Colors.white70,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          label,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _ring(int index, Color accent, bool connected) {
    final double t = (_pulse.value + index / 3) % 1.0;
    final double size = 170 + t * 80;
    return Opacity(
      opacity: (connected ? 0.30 : 0.10) * (1 - t),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: accent, width: 1.5),
        ),
      ),
    );
  }

  Widget _statusText() {
    final String text;
    if (c.isConnected) {
      text = 'محمي • ${formatDuration(c.elapsed)}';
    } else if (c.isBusy) {
      text = c.stageRaw == 'prepare' ? 'بانتظار إذن VPN…' : 'جاري إنشاء النفق…';
    } else {
      text = 'اضغط الزر للتشغيل';
    }
    return Text(
      text,
      style: TextStyle(
        fontSize: 13,
        color: c.isConnected ? kAccent : Colors.white54,
      ),
    );
  }

  Widget _stats() {
    final s = c.traffic;
    return GlassCard(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: <Widget>[
          _stat(Icons.south_rounded, 'تنزيل', formatBytes(s?.byteIn)),
          _divider(),
          _stat(Icons.north_rounded, 'رفع', formatBytes(s?.byteOut)),
          _divider(),
          _stat(Icons.timer_outlined, 'المدة', formatDuration(c.elapsed)),
        ],
      ),
    );
  }

  Widget _stat(IconData icon, String title, String value) {
    return Column(
      children: <Widget>[
        Icon(icon, size: 18, color: Colors.white38),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        Text(
          title,
          style: const TextStyle(fontSize: 11, color: Colors.white38),
        ),
      ],
    );
  }

  Widget _divider() {
    return Container(
      width: 1,
      height: 34,
      color: Colors.white.withOpacity(0.07),
    );
  }

  Widget _serverCard() {
    final server = c.current;
    return GestureDetector(
      onTap: openServers,
      child: GlassCard(
        child: Row(
          children: <Widget>[
            Text(server?.flag ?? '🌐', style: const TextStyle(fontSize: 26)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    server == null ? 'لم يتم اختيار سيرفر' : server.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    server == null
                        ? 'اضغط لاختيار سيرفر من القائمة'
                        : '${server.ip} • ${server.speedLabel}',
                    style: const TextStyle(fontSize: 11, color: Colors.white38),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_left_rounded, color: Colors.white.withOpacity(0.5)),
          ],
        ),
      ),
    );
  }

  void openServers() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ServersScreen()),
    );
  }

  void openPortalTools() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PortalScreen()),
    );
  }

  Widget _portalBanner() {
    return GestureDetector(
      onTap: openPortalTools,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: kViolet.withOpacity(0.14),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kViolet.withOpacity(0.45)),
        ),
        child: Row(
          children: <Widget>[
            const Icon(Icons.lock_outline_rounded, size: 18, color: kViolet),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'هذه الشبكة مقفلة ببوابة دفع — اضغط لأدوات التجاوز',
                style: TextStyle(fontSize: 12),
              ),
            ),
            const Icon(Icons.chevron_left_rounded, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _actions() {
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: _actionButton(Icons.public_rounded, 'السيرفرات', openServers),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _actionButton(
                Icons.travel_explore_rounded,
                'أدوات الشبكة',
                openPortalTools,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: _actionButton(
            Icons.file_upload_outlined,
            'استيراد .ovpn',
            _importDialog,
          ),
        ),
      ],
    );
  }

  Widget _actionButton(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 18, color: kAccent),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(fontSize: 13)),
          ],
        ),
      ),
    );
  }

  Widget _errorBox() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF3A1220).withOpacity(0.7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF7C2740)),
      ),
      child: Text(
        c.lastError ?? '',
        style: const TextStyle(fontSize: 12, color: Color(0xFFFFB4C6)),
      ),
    );
  }

  Future<void> _importDialog() async {
    final nameController = TextEditingController(text: 'سيرفري الخاص');
    final configController = TextEditingController();
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: kCard,
        title: const Text('استيراد إعداد OpenVPN'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'اسم السيرفر'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: configController,
                minLines: 5,
                maxLines: 9,
                decoration: const InputDecoration(
                  labelText: 'الصق محتوى ملف .ovpn',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok == true && configController.text.trim().isNotEmpty) {
      await c.addCustomServer(
        nameController.text.trim().isEmpty
            ? 'سيرفري'
            : nameController.text.trim(),
        configController.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تمت إضافة السيرفر ✅')),
      );
    }
  }
}
