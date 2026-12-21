import 'package:flutter/material.dart';

import '../ui.dart';
import '../vpn_controller.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final VpnController c = VpnController.instance;

  @override
  void initState() {
    super.initState();
    c.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    c.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFF0A1730), Color(0xFF04070F)],
          ),
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: <Widget>[
            GlassCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: <Widget>[
                  SwitchListTile.adaptive(
                    value: c.autoConnect,
                    onChanged: c.setAutoConnect,
                    title: const Text('اتصال تلقائي'),
                    subtitle: const Text(
                      'يتصل فوراً عند فتح التطبيق وعند دخول أي شبكة جديدة',
                      style: TextStyle(fontSize: 11, color: Colors.white38),
                    ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    value: c.autoSwitch,
                    onChanged: c.setAutoSwitch,
                    title: const Text('تبديل تلقائي للسيرفر'),
                    subtitle: const Text(
                      'إذا فشل سيرفر ينتقل لواحد آخر تلقائياً',
                      style: TextStyle(fontSize: 11, color: Colors.white38),
                    ),
                  ),
                  SwitchListTile.adaptive(
                    value: c.wifiOnly,
                    onChanged: c.setWifiOnly,
                    title: const Text('الاتصال التلقائي على Wi-Fi فقط'),
                    subtitle: const Text(
                      'يوفر بيانات الجوال',
                      style: TextStyle(fontSize: 11, color: Colors.white38),
                    ),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    value: c.autoOpenPortal,
                    onChanged: c.setAutoOpenPortal,
                    title: const Text('كشف بوابات الدفع تلقائياً'),
                    subtitle: const Text(
                      'إذا كانت الشبكة مطلوبة بكرت/تسجيل يفتح صفحتها فوراً',
                      style: TextStyle(fontSize: 11, color: Colors.white38),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            GlassCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: <Widget>[
                  ListTile(
                    leading: const Icon(Icons.security_rounded, color: kAccent),
                    title: const Text('الاتصال الدائم (Always-on)'),
                    subtitle: const Text(
                      'فعّله من إعدادات النظام ليعمل VPN تلقائياً بعد إعادة التشغيل',
                      style: TextStyle(fontSize: 11, color: Colors.white38),
                    ),
                    trailing: const Icon(Icons.chevron_left_rounded, size: 20),
                    onTap: c.openSystemVpnSettings,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.logout_rounded, color: Colors.white54),
                    title: const Text('قطع الاتصال'),
                    onTap: c.disconnect,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Text(
                        'سجل الاتصال',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: c.clearLogs,
                        child: const Text('مسح'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 180,
                    child: c.logs.isEmpty
                        ? const Center(
                            child: Text(
                              'لا يوجد سجل بعد',
                              style: TextStyle(fontSize: 12, color: Colors.white24),
                            ),
                          )
                        : ListView.builder(
                            reverse: true,
                            itemCount: c.logs.length,
                            itemBuilder: (BuildContext context, int i) {
                              final line = c.logs[c.logs.length - 1 - i];
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Text(
                                  line,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white38,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Center(
              child: Text(
                'بلا قيود VPN — الإصدار 1.0.0',
                style: TextStyle(fontSize: 11, color: Colors.white24),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
