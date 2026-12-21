import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// سيرفر OpenVPN جاهز للاتصال.
class VpnServer {
  VpnServer({
    required this.hostName,
    required this.ip,
    required this.countryShort,
    required this.config,
    this.score = 0,
    this.speed = 0,
    this.sessions = 0,
    this.custom = false,
  });

  VpnServer.custom({required String name, required this.config})
      : hostName = name,
        ip = '—',
        countryShort = '',
        score = 0,
        speed = 0,
        sessions = 0,
        custom = true;

  final String hostName;
  final String ip;
  final String countryShort;
  final String config;
  final int score;
  final int speed;
  final int sessions;
  final bool custom;

  String get flag => custom ? '📄' : flagEmoji(countryShort);

  String get countryLabel => custom ? 'ملف خاص' : arabicCountry(countryShort);

  String get displayName => custom ? hostName : '$countryLabel — $hostName';

  String get speedLabel {
    if (speed <= 0) return '—';
    final mbps = speed / 1000000;
    return '${mbps.toStringAsFixed(mbps >= 10 ? 0 : 1)} Mb';
  }

  Map<String, String> toJson() => <String, String>{'name': hostName, 'config': config};
}

const Map<String, String> _arabicCountries = <String, String>{
  'JP': 'اليابان', 'KR': 'كوريا الجنوبية', 'TH': 'تايلاند', 'US': 'الولايات المتحدة',
  'GB': 'بريطانيا', 'DE': 'ألمانيا', 'FR': 'فرنسا', 'NL': 'هولندا', 'CA': 'كندا',
  'VN': 'فيتنام', 'ID': 'إندونيسيا', 'MY': 'ماليزيا', 'SG': 'سنغافورة', 'IN': 'الهند',
  'RU': 'روسيا', 'TR': 'تركيا', 'UA': 'أوكرانيا', 'PL': 'بولندا', 'RO': 'رومانيا',
  'BR': 'البرازيل', 'AU': 'أستراليا', 'IT': 'إيطاليا', 'ES': 'إسبانيا', 'SE': 'السويد',
  'NO': 'النرويج', 'FI': 'فنلندا', 'DK': 'الدنمارك', 'CH': 'سويسرا', 'AT': 'النمسا',
  'CZ': 'التشيك', 'HU': 'المجر', 'BG': 'بلغاريا', 'RS': 'صربيا', 'GR': 'اليونان',
  'IE': 'أيرلندا', 'BE': 'بلجيكا', 'PT': 'البرتغال', 'MX': 'المكسيك', 'AR': 'الأرجنتين',
  'CL': 'تشيلي', 'ZA': 'جنوب أفريقيا', 'EG': 'مصر', 'AE': 'الإمارات', 'SA': 'السعودية',
  'IL': 'إسرائيل', 'CN': 'الصين', 'HK': 'هونغ كونغ', 'TW': 'تايوان', 'PH': 'الفلبين',
  'KZ': 'كازاخستان', 'MD': 'مولدوفا', 'LT': 'ليتوانيا', 'LV': 'لاتفيا', 'EE': 'إستونيا',
  'SK': 'سلوفاكيا', 'SI': 'سلوفينيا', 'HR': 'كرواتيا', 'IS': 'آيسلندا', 'NZ': 'نيوزيلندا',
  'PE': 'بيرو', 'CO': 'كولومبيا', 'IR': 'إيران', 'IQ': 'العراق', 'JO': 'الأردن',
  'KW': 'الكويت', 'QA': 'قطر', 'OM': 'عُمان', 'BH': 'البحرين', 'LB': 'لبنان',
  'MA': 'المغرب', 'DZ': 'الجزائر', 'TN': 'تونس', 'LY': 'ليبيا', 'SD': 'السودان',
  'YE': 'اليمن', 'SY': 'سوريا', 'PS': 'فلسطين',
};

String arabicCountry(String code) {
  final upper = code.toUpperCase();
  return _arabicCountries[upper] ?? (upper.isEmpty ? 'سيرفر' : upper);
}

String flagEmoji(String code) {
  if (code.length != 2) return '🌐';
  final upper = code.toUpperCase();
  const base = 0x1F1E6 - 0x41;
  return String.fromCharCodes(<int>[
    base + upper.codeUnitAt(0),
    base + upper.codeUnitAt(1),
  ]);
}

/// يجلب قائمة سيرفرات مجانية عامة (VPN Gate) مع إعدادات OpenVPN جاهزة.
Future<List<VpnServer>> fetchVpnGateServers() async {
  final client = http.Client();
  try {
    final res = await client
        .get(
          Uri.parse('https://www.vpngate.net/api/iphone/'),
          headers: const <String, String>{
            'User-Agent': 'Mozilla/5.0 (Linux; Android 13; Mobile)',
            'Accept': 'text/plain,*/*',
          },
        )
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) {
      throw Exception('HTTP ${res.statusCode}');
    }
    return parseVpnGate(res.body);
  } finally {
    client.close();
  }
}

List<VpnServer> parseVpnGate(String body) {
  final result = <VpnServer>[];
  for (final rawLine in const LineSplitter().convert(body)) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith('*') || line.startsWith('#')) continue;
    final parts = line.split(',');
    if (parts.length < 15) continue;
    final encoded = parts.last.trim();
    if (encoded.isEmpty) continue;
    String config;
    try {
      config = utf8.decode(base64.decode(encoded.replaceAll(RegExp(r'\s'), '')));
    } catch (_) {
      continue;
    }
    result.add(
      VpnServer(
        hostName: parts[0],
        ip: parts[1],
        score: int.tryParse(parts[2]) ?? 0,
        speed: int.tryParse(parts[5]) ?? 0,
        countryShort: parts[7],
        sessions: int.tryParse(parts[8]) ?? 0,
        config: config,
      ),
    );
  }
  result.sort((a, b) => b.score.compareTo(a.score));
  return result;
}

/// زمن الاستجابة التقريبي (بالمللي ثانية) لعنوان IP.
Future<int> measureLatency(String ip, {int port = 443}) async {
  if (ip.isEmpty || ip == '—') return -1;
  final watch = Stopwatch()..start();
  try {
    final socket = await Socket.connect(
      ip,
      port,
      timeout: const Duration(milliseconds: 2500),
    );
    socket.destroy();
    return watch.elapsedMilliseconds;
  } catch (_) {
    return -1;
  }
}
