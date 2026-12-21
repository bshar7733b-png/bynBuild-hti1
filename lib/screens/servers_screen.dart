import 'package:flutter/material.dart';

import '../servers.dart';
import '../ui.dart';
import '../vpn_controller.dart';

class ServersScreen extends StatefulWidget {
  const ServersScreen({super.key});

  @override
  State<ServersScreen> createState() => _ServersScreenState();
}

class _ServersScreenState extends State<ServersScreen> {
  final VpnController c = VpnController.instance;
  final TextEditingController _search = TextEditingController();
  final Map<String, int> _pings = <String, int>{};
  String _query = '';

  @override
  void initState() {
    super.initState();
    c.addListener(_refresh);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (c.servers.isEmpty) c.loadServers();
    });
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    c.removeListener(_refresh);
    _search.dispose();
    super.dispose();
  }

  List<VpnServer> get _filtered {
    final list = c.allServers;
    if (_query.trim().isEmpty) return list;
    final q = _query.trim().toLowerCase();
    return list.where((VpnServer s) {
      return s.hostName.toLowerCase().contains(q) ||
          arabicCountry(s.countryShort).contains(q) ||
          s.countryShort.toLowerCase().contains(q) ||
          s.ip.contains(q);
    }).toList();
  }

  Future<void> _connect(VpnServer server) async {
    Navigator.of(context).pop();
    await c.connectTo(server);
  }

  Future<void> _ping(VpnServer server) async {
    setState(() => _pings[server.hostName] = -2);
    final ms = await measureLatency(server.ip);
    if (!mounted) return;
    setState(() => _pings[server.hostName] = ms);
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    return Scaffold(
      appBar: AppBar(
        title: const Text('السيرفرات'),
        actions: <Widget>[
          IconButton(
            onPressed: c.loadingServers ? null : c.loadServers,
            icon: c.loadingServers
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFF0A1730), Color(0xFF04070F)],
          ),
        ),
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: TextField(
                controller: _search,
                onChanged: (String v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'ابحث عن دولة أو سيرفر…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  filled: true,
                  fillColor: Colors.white.withOpacity(0.05),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 4),
                ),
              ),
            ),
            if (c.loadingServers && list.isEmpty)
              const Expanded(
                child: Center(child: CircularProgressIndicator()),
              )
            else if (list.isEmpty)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.cloud_off_rounded,
                          size: 42,
                          color: Colors.white24,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          c.lastError ?? 'لا توجد نتائج',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white54),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: c.loadServers,
                          child: const Text('تحديث القائمة'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (BuildContext context, int i) {
                    final s = list[i];
                    return _tile(s);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(VpnServer server) {
    final int? ping = _pings[server.hostName];
    final bool active = c.current?.hostName == server.hostName;

    String pingText;
    Color pingColor;
    if (ping == null) {
      pingText = '—';
      pingColor = Colors.white38;
    } else if (ping == -2) {
      pingText = '…';
      pingColor = Colors.white38;
    } else if (ping < 0) {
      pingText = '✕';
      pingColor = Colors.redAccent;
    } else {
      pingText = '$ping ms';
      pingColor = ping < 200
          ? kAccent
          : (ping < 500 ? Colors.amber : Colors.orange);
    }

    return Material(
      color: Colors.white.withOpacity(active ? 0.09 : 0.04),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _connect(server),
        onLongPress: () => _ping(server),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: <Widget>[
              Text(server.flag, style: const TextStyle(fontSize: 24)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      server.countryLabel,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      server.custom
                          ? 'إعداد مستورد'
                          : '${server.hostName} • ${server.speedLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white38,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                pingText,
                style: TextStyle(fontSize: 11, color: pingColor),
              ),
              const SizedBox(width: 8),
              Icon(
                active ? Icons.check_circle_rounded : Icons.chevron_left_rounded,
                size: 20,
                color: active ? kAccent : Colors.white24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
