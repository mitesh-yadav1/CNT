import 'package:flutter/material.dart';

/// Pixel-sampled palette matching the official YPT Android dark theme.
abstract final class YptColors {
  static const Color bg = Color(0xFF111111);
  static const Color bgSub = Color(0xFF121212);
  static const Color card = Color(0xFF1C1C1E);
  static const Color cardAlt = Color(0xFF232323);
  static const Color pill = Color(0xFF252525);
  static const Color menuSurface = Color(0xFF282828);
  static const Color navBg = Color(0xFF212121);
  static const Color navActive = Color(0xFF424242);
  static const Color border = Color(0xFF333333);
  static const Color divider = Color(0xFF222222);

  static const Color orange = Color(0xFFFF7425);
  static const Color orangeTint = Color(0xFF35251B);
  static const Color warmCard = Color(0xFF2E231F);
  static const Color calPillBg = Color(0xFF2B1A0E);
  static const Color overdueBg = Color(0xFF221514);
  static const Color overdueAccent = Color(0xFFE5534B);
  static const Color noDateBg = Color(0xFF1D1D1D);
  static const Color unreadRed = Color(0xFFF44336);
  static const Color eventRed = Color(0xFFE53935);
  static const Color todayBadgeBg = Color(0xFFE2E2E2);
  static const Color studyingGreen = Color(0xFF4CAF50);

  static const Color textPrimary = Color(0xFFF2F2F2);
  static const Color textSecondary = Color(0xFF9E9E9E);
  static const Color textMuted = Color(0xFF6E6E6E);

  /// Fallback subject colors matching YPT screenshot dots.
  static const List<Color> subjectPalette = [
    Color(0xFFC2185B),
    Color(0xFFFDD835),
    Color(0xFF388E3C),
    Color(0xFF4A148C),
    Color(0xFFFF7425),
    Color(0xFF1E88E5),
  ];
}

/// Formats milliseconds as `H:MM:SS` (no leading zero on single-digit hours),
/// matching YPT Android's home timer and subject rows (e.g. `1:47:54`, `0:00:00`).
String fmtYptClock(int ms) {
  final safe = ms < 0 ? 0 : ms;
  final d = Duration(milliseconds: safe);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.inHours}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

/// Formats milliseconds as `H:MM` for Calendar pills (e.g. `0:48`, `2:16`, `1:47`).
String fmtYptHm(int ms) {
  final safe = ms < 0 ? 0 : ms;
  final totalMin = safe ~/ 60000;
  final h = totalMin ~/ 60;
  final m = totalMin % 60;
  return '$h:${m.toString().padLeft(2, '0')}';
}

/// Formats milliseconds as compact human text (`4m 39s`, `4h 38m`, `19s`).
String fmtYptHuman(int ms) {
  final safe = ms < 0 ? 0 : ms;
  final totalSec = safe ~/ 1000;
  final h = totalSec ~/ 3600;
  final m = (totalSec % 3600) ~/ 60;
  final s = totalSec % 60;
  if (h > 0 && m > 0) return '${h}h ${m}m';
  if (h > 0) return '${h}h';
  if (m > 0 && s > 0) return '${m}m ${s}s';
  if (m > 0) return '${m}m';
  return '${s}s';
}

/// Formats milliseconds as `1H 47M` for the Planner header.
String fmtYptHeaderHm(int ms) {
  final safe = ms < 0 ? 0 : ms;
  final totalMin = safe ~/ 60000;
  final h = totalMin ~/ 60;
  final m = totalMin % 60;
  if (h > 0) return '${h}H ${m.toString().padLeft(2, '0')}M';
  return '${m}M';
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _monthsShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String fmtYptShortDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${d.month}/${d.day}';

String fmtYptFullDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${d.month}/${d.day}/${d.year}';

String fmtYptMonthShort(int month) =>
    _monthsShort[(month - 1).clamp(0, 11)];

String fmtYptWeekdayShort(DateTime d) => _weekdays[d.weekday - 1];

String fmtYptIsoDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String fmtYptTime12h(DateTime d) {
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final suffix = d.hour < 12 ? 'AM' : 'PM';
  return '$h12:${d.minute.toString().padLeft(2, '0')} $suffix';
}

/// Centered responsive wrapper so phone windows (`440x840`) render edge-to-edge
/// and wide desktop windows keep crisp YPT Android proportions.
class YptConstrainedBody extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const YptConstrainedBody({
    super.key,
    required this.child,
    this.maxWidth = 560,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Returns high-contrast icon color (dark for bright circles like yellow/orange/pink).
Color yptPlayIconColor(Color circleColor) {
  return circleColor.computeLuminance() > 0.14
      ? const Color(0xFF111111)
      : const Color(0xFF111111);
}

/// Dark rounded pill surface used in top bars, filter bars, and Edit subject.
class YptPillButton extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final Color? borderColor;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  const YptPillButton({
    super.key,
    required this.child,
    this.onTap,
    this.backgroundColor,
    this.borderColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    this.borderRadius = 20,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor ?? YptColors.pill,
      borderRadius: BorderRadius.circular(borderRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(borderRadius),
        onTap: onTap,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            border: borderColor != null
                ? Border.all(color: borderColor!, width: 1)
                : null,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Custom calendar icon with "31" inside, matching YPT's bottom nav bar.
class YptCalendarNavIcon extends StatelessWidget {
  final bool selected;
  final double size;

  const YptCalendarNavIcon({
    super.key,
    required this.selected,
    this.size = 22,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? const Color(0xFF1A1A1A) : YptColors.textPrimary;
    final bg = selected ? YptColors.textPrimary : Colors.transparent;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5.5),
        border: Border.all(
          color: YptColors.textPrimary,
          width: selected ? 0 : 1.7,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        '31',
        style: TextStyle(
          color: fg,
          fontSize: size * 0.48,
          fontWeight: FontWeight.w800,
          height: 1.0,
        ),
      ),
    );
  }
}
