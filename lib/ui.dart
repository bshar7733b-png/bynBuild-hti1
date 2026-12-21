import 'package:flutter/material.dart';

const Color kBg = Color(0xFF060B18);
const Color kAccent = Color(0xFF23E6C8);
const Color kViolet = Color(0xFF7C5CFF);
const Color kCard = Color(0xFF0E1730);

ThemeData buildTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: kBg,
    colorScheme: const ColorScheme.dark(
      primary: kAccent,
      secondary: kViolet,
      surface: kCard,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: kAccent),
  );
}

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor ?? Colors.white.withOpacity(0.08)),
      ),
      child: child,
    );
  }
}

String _fixed(double v) => v.toStringAsFixed(v >= 10 || v == 0 ? 0 : 1);

String formatSize(double bytes) {
  if (bytes <= 0) return '0 KB';
  const units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes;
  var i = 0;
  while (value >= 1024 && i < units.length - 1) {
    value /= 1024;
    i++;
  }
  return '${_fixed(value)} ${units[i]}';
}

String formatBytes(String? raw) {
  if (raw == null || raw.isEmpty) return '0 KB';
  return formatSize(double.tryParse(raw) ?? 0);
}

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}
