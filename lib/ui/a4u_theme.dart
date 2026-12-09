// Aptitude 4 Us — shared design tokens + reusable widgets for the redesign.
// Every screen file imports this one. Requires: google_fonts (see README).

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Colour palette.
class A4UColors {
  A4UColors._();
  static const navy = Color(0xFF0B1530);
  static const navyDeep = Color(0xFF070E20);
  static const navyCard = Color(0xFF13234A);
  static const teal = Color(0xFF12B3A0);
  static const tealBright = Color(0xFF2DD4BF);
  static const tealInk = Color(0xFF06201C); // text on teal
  static const tealText = Color(0xFF0B7A6D); // teal text on light bg
  static const tealSoft = Color(0xFFDDF5F1);
  static const blueSoft = Color(0xFFE6EEFF);
  static const blueInk = Color(0xFF1E3A8A);
  static const bg = Color(0xFFF5F7FA);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE3E7EF);
  static const borderSoft = Color(0xFFE9EDF3);
  static const fill = Color(0xFFF0F3F8);
  static const chip = Color(0xFFE9EDF3);
  static const muted = Color(0xFF5B6478);
  static const body = Color(0xFF3A4358);
  static const faint = Color(0xFF8F9AB3);
  static const mutedOnDark = Color(0xFFB9C3D9);
  static const softOnDark = Color(0xFFDCE3F1);
  static const navInactive = Color(0xFFC9D1E3);
  static const amberSoft = Color(0xFFFFF1DE);
  static const amberInk = Color(0xFFA14E00);
  static const redSoft = Color(0xFFFDECEC);
  static const redInk = Color(0xFFB42318);
  static const pdfSoft = Color(0xFFFFE9E4);
  static const pdfInk = Color(0xFFB4321B);
  static const online = Color(0xFF22C55E);
}

/// Typography: Plus Jakarta Sans for headings, Inter for everything else.
class A4UText {
  A4UText._();

  static TextStyle heading(
    double size, {
    Color color = A4UColors.navy,
    FontWeight weight = FontWeight.w700,
    double? letterSpacing,
    double height = 1.2,
  }) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing ?? (size >= 24 ? -0.5 : 0),
      );

  static TextStyle body(
    double size, {
    Color color = A4UColors.navy,
    FontWeight weight = FontWeight.w400,
    double height = 1.4,
    double letterSpacing = 0,
  }) =>
      GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  /// Small uppercase label ("FRIDAY, 4 DECEMBER", "INCLUDED WITH YOUR PLAN").
  static TextStyle overline({Color color = A4UColors.muted}) => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: color,
        letterSpacing: 0.6,
      );
}

class A4UShadows {
  A4UShadows._();
  static const card = [
    BoxShadow(color: Color(0x0A0B1530), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0D0B1530), blurRadius: 18, offset: Offset(0, 6)),
  ];
  static const raised = [
    BoxShadow(color: Color(0x1A0B1530), blurRadius: 28, offset: Offset(0, 10)),
  ];
  static const nav = [
    BoxShadow(color: Color(0x470B1530), blurRadius: 30, offset: Offset(0, 14)),
  ];
}

/// App-wide ThemeData. Use in MaterialApp(theme: A4UTheme.light()).
class A4UTheme {
  A4UTheme._();
  static ThemeData light() {
    final base = ThemeData(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: A4UColors.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: A4UColors.teal,
        primary: A4UColors.navy,
        secondary: A4UColors.teal,
        surface: A4UColors.surface,
      ),
      textTheme: GoogleFonts.interTextTheme(base.textTheme),
    );
  }
}

// ─────────────────────────── Reusable widgets ───────────────────────────

/// Rounded square that holds an icon (or any child).
class A4UIconTile extends StatelessWidget {
  const A4UIconTile({
    super.key,
    this.icon,
    this.child,
    this.size = 44,
    this.radius = 14,
    this.background = A4UColors.blueSoft,
    this.foreground = A4UColors.blueInk,
    this.iconSize = 20,
  });

  final IconData? icon;
  final Widget? child;
  final double size;
  final double radius;
  final Color background;
  final Color foreground;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child ?? Icon(icon, size: iconSize, color: foreground),
    );
  }
}

/// Small rounded label ("Updated", "New", "6 enrolled").
class A4UPill extends StatelessWidget {
  const A4UPill(
    this.label, {
    super.key,
    this.background = A4UColors.tealSoft,
    this.foreground = A4UColors.tealText,
    this.fontSize = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
  });

  final String label;
  final Color background;
  final Color foreground;
  final double fontSize;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: A4UText.body(fontSize, color: foreground, weight: FontWeight.w600, height: 1.2),
      ),
    );
  }
}

/// Tappable surface with rounded ink ripple.
class A4UTappable extends StatelessWidget {
  const A4UTappable({
    super.key,
    required this.child,
    this.onTap,
    this.radius = 20,
    this.color = A4UColors.surface,
    this.shadow,
    this.border,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double radius;
  final Color color;
  final List<BoxShadow>? shadow;
  final BoxBorder? border;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(borderRadius: r, boxShadow: shadow, border: border, color: color),
      child: Material(
        color: Colors.transparent,
        borderRadius: r,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// 44×44 square icon button (back, refresh, fullscreen…).
class A4USquareButton extends StatelessWidget {
  const A4USquareButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.dark = false,
    this.outlined = false,
    this.size = 44,
    this.background,
  });

  /// Back button preset.
  const A4USquareButton.back({
    super.key,
    required this.onTap,
    this.dark = false,
    this.outlined = true,
    this.size = 44,
    this.background,
  })  : icon = Icons.chevron_left_rounded,
        tooltip = 'Back';

  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;
  final bool dark;
  final bool outlined;
  final double size;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final bg = background ??
        (dark ? const Color(0x14FFFFFF) : (outlined ? A4UColors.surface : A4UColors.fill));
    final fg = dark ? Colors.white : A4UColors.navy;
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: size,
        height: size,
        child: A4UTappable(
          onTap: onTap,
          radius: 14,
          color: bg,
          border: (!dark && outlined) ? Border.all(color: A4UColors.border) : null,
          child: Center(child: Icon(icon, size: 22, color: fg)),
        ),
      ),
    );
  }
}

/// Decorative ring used in navy headers. Place inside a Stack.
class A4UDecorRing extends StatelessWidget {
  const A4UDecorRing({
    super.key,
    required this.size,
    this.stroke = 30,
    this.color = const Color(0x2E12B3A0),
    this.filled = false,
  });

  final double size;
  final double stroke;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: filled ? color : null,
          border: filled ? null : Border.all(color: color, width: stroke),
        ),
      ),
    );
  }
}

/// Navy header with rounded bottom corners and a decorative ring.
class A4UNavyHeader extends StatelessWidget {
  const A4UNavyHeader({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 28),
    this.ringRight = -60,
    this.ringTop,
    this.ringBottom = -90,
    this.ringLeft,
    this.ringSize = 240,
  });

  final Widget child;
  final EdgeInsets padding;
  final double? ringRight, ringTop, ringBottom, ringLeft;
  final double ringSize;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: Container(
        width: double.infinity,
        color: A4UColors.navy,
        child: Stack(
          children: [
            Positioned(
              right: ringLeft == null ? ringRight : null,
              left: ringLeft,
              top: ringTop,
              bottom: ringTop == null ? ringBottom : null,
              child: A4UDecorRing(size: ringSize, stroke: ringSize * 0.15),
            ),
            SafeArea(
              bottom: false,
              child: Padding(padding: padding, child: child),
            ),
          ],
        ),
      ),
    );
  }
}

/// Floating navy tab bar (Home / Profile). Put it in Scaffold.bottomNavigationBar
/// or in a Stack at the bottom. Set Scaffold(extendBody: true) so content scrolls under it.
class A4UFloatingNavBar extends StatelessWidget {
  const A4UFloatingNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  static const _items = [
    (Icons.home_rounded, 'Home'),
    (Icons.person_outline_rounded, 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 16),
      child: Center(
        heightFactor: 1,
        child: Container(
          width: 278,
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: A4UColors.navy,
            borderRadius: BorderRadius.circular(22),
            boxShadow: A4UShadows.nav,
          ),
          child: Row(
            children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: _NavItem(
                    icon: _items[i].$1,
                    label: _items[i].$2,
                    selected: i == currentIndex,
                    onTap: () => onTap(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? A4UColors.tealInk : A4UColors.navInactive;
    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        height: 44,
        decoration: BoxDecoration(
          color: selected ? A4UColors.teal : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: fg),
                const SizedBox(width: 8),
                Text(label,
                    style: A4UText.body(14,
                        color: fg, weight: selected ? FontWeight.w600 : FontWeight.w500)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-width primary button (navy) and secondary (outlined).
class A4UButton extends StatelessWidget {
  const A4UButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.variant = A4UButtonVariant.primary,
    this.height = 56,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailingIcon;
  final A4UButtonVariant variant;
  final double height;

  @override
  Widget build(BuildContext context) {
    late Color bg, fg;
    BoxBorder? border;
    List<BoxShadow>? shadow;
    switch (variant) {
      case A4UButtonVariant.primary:
        bg = A4UColors.navy;
        fg = Colors.white;
        shadow = const [BoxShadow(color: Color(0x380B1530), blurRadius: 24, offset: Offset(0, 12))];
      case A4UButtonVariant.outline:
        bg = Colors.transparent;
        fg = A4UColors.navy;
        border = Border.all(color: const Color(0xFFD3D9E5));
      case A4UButtonVariant.danger:
        bg = A4UColors.redSoft;
        fg = A4UColors.redInk;
    }
    return SizedBox(
      width: double.infinity,
      height: height,
      child: A4UTappable(
        onTap: onPressed,
        radius: 18,
        color: bg,
        border: border,
        shadow: shadow,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[Icon(icon, size: 19, color: fg), const SizedBox(width: 10)],
            Text(label, style: A4UText.body(16, color: fg, weight: FontWeight.w600)),
            if (trailingIcon != null) ...[const SizedBox(width: 10), Icon(trailingIcon, size: 19, color: fg)],
          ],
        ),
      ),
    );
  }
}

enum A4UButtonVariant { primary, outline, danger }

/// "Aptitude4Us" wordmark with the teal 4.
class A4UWordmark extends StatelessWidget {
  const A4UWordmark({super.key, this.size = 16, this.color = A4UColors.navy, this.fourColor = const Color(0xFF0E9E8D)});
  final double size;
  final Color color;
  final Color fourColor;

  @override
  Widget build(BuildContext context) {
    final style = A4UText.heading(size, color: color, weight: FontWeight.w800, letterSpacing: 0.2);
    return Text.rich(TextSpan(style: style, children: [
      const TextSpan(text: 'Aptitude'),
      TextSpan(text: '4', style: style.copyWith(color: fourColor)),
      const TextSpan(text: 'Us'),
    ]));
  }
}

/// Avatar with white ring + optional online dot. Pass a NetworkImage / AssetImage.
class A4UAvatar extends StatelessWidget {
  const A4UAvatar({super.key, required this.image, this.size = 44, this.online = true, this.onTap});
  final ImageProvider image;
  final double size;
  final bool online;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x1A0B1530), blurRadius: 8, offset: Offset(0, 2))],
              ),
              child: CircleAvatar(radius: size / 2 - 2, backgroundImage: image),
            ),
            if (online)
              Positioned(
                right: 1,
                bottom: 1,
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: A4UColors.online,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Breadcrumb row used on sub-pages: [back]  Course 1 / Module 1
class A4UBreadcrumbBar extends StatelessWidget {
  const A4UBreadcrumbBar({super.key, required this.onBack, required this.trail, this.current});
  final VoidCallback onBack;
  final List<String> trail;
  final String? current;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        A4USquareButton.back(onTap: onBack),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: A4UText.body(13, color: A4UColors.muted),
              children: [
                TextSpan(text: trail.join('  /  ')),
                if (current != null) ...[
                  const TextSpan(text: '  /  '),
                  TextSpan(text: current, style: A4UText.body(13, weight: FontWeight.w600)),
                ],
              ],
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
