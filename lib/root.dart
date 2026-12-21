import 'dart:io';

/// نتيجة تنفيذ أمر في الشل.
class ShellResult {
  ShellResult(this.code, this.out, this.err);

  final int code;
  final String out;
  final String err;

  bool get ok => code == 0;

  String get text {
    final String o = out.trim();
    if (o.isNotEmpty) return o;
    return err.trim();
  }

  @override
  String toString() => '[$code] $text';
}

/// تنفيذ أوامر النظام، مع صلاحيات root عند توفّرها.
class Root {
  static String? _suPath;
  static bool _probed = false;

  /// يبحث عن ملف `su` القابل للتنفيذ ويعيد مساره.
  static Future<String?> suPath({bool refresh = false}) async {
    if (_probed && !refresh) return _suPath;
    _probed = true;
    _suPath = null;

    const List<String> candidates = <String>[
      '/system/bin/su',
      '/system/xbin/su',
      '/sbin/su',
      '/su/bin/su',
      '/debug_ramdisk/su',
      '/system/sbin/su',
      'su',
    ];

    for (final String path in candidates) {
      try {
        final ProcessResult r = await Process.run(path, <String>['-c', 'id']);
        final String out = '${r.stdout}';
        if (r.exitCode == 0 && out.contains('uid=0')) {
          _suPath = path;
          return path;
        }
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  static Future<bool> available({bool refresh = false}) async =>
      (await suPath(refresh: refresh)) != null;

  static Future<ShellResult> su(String cmd) async {
    final String? path = await suPath();
    if (path == null) {
      return ShellResult(-1, '', 'root غير متاح');
    }
    try {
      final ProcessResult r =
          await Process.run(path, <String>['-c', cmd]).timeout(
        const Duration(seconds: 90),
      );
      return ShellResult(r.exitCode, '${r.stdout}', '${r.stderr}');
    } catch (e) {
      return ShellResult(-1, '', '$e');
    }
  }

  static Future<ShellResult> sh(String cmd) async {
    try {
      final ProcessResult r =
          await Process.run('sh', <String>['-c', cmd]).timeout(
        const Duration(seconds: 40),
      );
      return ShellResult(r.exitCode, '${r.stdout}', '${r.stderr}');
    } catch (e) {
      return ShellResult(-1, '', '$e');
    }
  }

  /// ينفّذ بـ root إن أمكن، وإلا بشكل عادي.
  static Future<ShellResult> smart(String cmd) async {
    if (await available()) return su(cmd);
    return sh(cmd);
  }
}
