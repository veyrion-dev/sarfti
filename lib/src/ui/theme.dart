/// Sarfti visual system: calm grouped background, iPhone-style glass only
/// on floating controls (bottom bar, sheets headers, segmented control),
/// spring motion, press scale 0.97 with spring-back and no ripple.
/// List cards are near-opaque and never carry backdrop blur.
library;

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

abstract final class SarftiColors {
  static const deepGreen = Color(0xFF0B4F3A);
  static const green = Color(0xFF0E7C5B);
  static const mint = Color(0xFF3FCDBC);
  static const amber = Color(0xFFF2B33D);
  static const cream = Color(0xFFFFF6E5);
  static const danger = Color(0xFFD6455B);
  static const income = Color(0xFF0E7C5B);
  static const expense = Color(0xFFD6455B);
}

ThemeData sarftiTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: SarftiColors.green,
        brightness: brightness,
      ).copyWith(
        primary: dark ? SarftiColors.mint : SarftiColors.green,
        secondary: SarftiColors.amber,
        surface: dark ? const Color(0xFF101613) : const Color(0xFFF7F4EC),
      );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    // Roboto is Android's system font; Arabic glyphs fall back to the
    // system Noto Arabic fonts. Named explicitly so rendering (and
    // golden screenshots with real fonts loaded) is deterministic.
    fontFamily: 'Roboto',
    fontFamilyFallback: const ['Noto Sans Arabic', 'Noto Kufi Arabic'],
    colorScheme: scheme,
    scaffoldBackgroundColor: dark
        ? const Color(0xFF0C100E)
        : const Color(0xFFF3EFE4),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textTheme: const TextTheme(
      displaySmall: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.5),
      headlineSmall: TextStyle(fontWeight: FontWeight.w800),
      titleLarge: TextStyle(fontWeight: FontWeight.w700),
      titleMedium: TextStyle(fontWeight: FontWeight.w700),
      bodyMedium: TextStyle(height: 1.35),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark
          ? Colors.white.withValues(alpha: 0.06)
          : Colors.white.withValues(alpha: 0.75),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: dark ? Colors.white12 : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: SarftiColors.green, width: 1.6),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      side: BorderSide.none,
    ),
  );
}

/// Page background: soft vertical wash with a mint glow the glass can
/// refract. Content scrolls underneath floating controls.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF0E1A14), Color(0xFF0C100E)]
              : const [Color(0xFFEAF3EC), Color(0xFFF3EFE4)],
        ),
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            top: -120,
            start: -80,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: SarftiColors.mint.withValues(alpha: dark ? 0.10 : 0.18),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// True glass surface for floating controls only.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 28,
    this.padding,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduceTransparency =
        MediaQuery.maybeOf(context)?.highContrast ?? false;
    final radius = BorderRadius.circular(borderRadius);
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: radius,
        color: reduceTransparency
            ? (dark ? const Color(0xFF1C2420) : Colors.white)
            : (dark
                  ? Colors.white.withValues(alpha: 0.10)
                  : Colors.white.withValues(alpha: 0.55)),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.75),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.10),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
    if (reduceTransparency) return content;
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: content,
      ),
    );
  }
}

/// Press feedback: scale to 0.97 with spring-back, no ripple.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? semanticLabel;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: 1,
    lowerBound: 0.9,
    upperBound: 1.05,
  );

  void _springTo(double target) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      _controller.value = target;
      return;
    }
    _controller.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 420, damping: 26),
        _controller.value,
        target,
        0,
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null ? null : (_) => _springTo(0.97),
        onTapUp: widget.onTap == null ? null : (_) => _springTo(1),
        onTapCancel: widget.onTap == null ? null : () => _springTo(1),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) =>
              Transform.scale(scale: _controller.value, child: child),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Near-opaque content card (no blur in scrolling lists).
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding, this.onTap});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final card = Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: dark
            ? Colors.white.withValues(alpha: 0.055)
            : Colors.white.withValues(alpha: 0.82),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.045),
        ),
      ),
      // Transparent Material so ListTile/SwitchListTile ink effects inside
      // the card paint correctly instead of asserting in debug builds.
      child: Material(type: MaterialType.transparency, child: child),
    );
    if (onTap == null) return card;
    return PressScale(onTap: onTap, child: card);
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4, top: 22, bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.titleMedium),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Animated progress bar (spring-ish ease, value changes animate).
class AnimatedProgress extends StatelessWidget {
  const AnimatedProgress({
    super.key,
    required this.ratio,
    required this.color,
    this.height = 9,
  });

  final double ratio;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: ratio.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: LinearProgressIndicator(
          value: value,
          minHeight: height,
          backgroundColor: dark
              ? Colors.white12
              : Colors.black.withValues(alpha: 0.07),
          valueColor: AlwaysStoppedAnimation(color),
        ),
      ),
    );
  }
}

const Map<String, IconData> kIconChoices = {
  'wallet': Icons.account_balance_wallet_rounded,
  'cash': Icons.payments_rounded,
  'bank': Icons.account_balance_rounded,
  'phone': Icons.phone_iphone_rounded,
  'food': Icons.restaurant_rounded,
  'cart': Icons.shopping_cart_rounded,
  'car': Icons.directions_car_rounded,
  'bolt': Icons.bolt_rounded,
  'home': Icons.home_rounded,
  'health': Icons.favorite_rounded,
  'book': Icons.menu_book_rounded,
  'bag': Icons.shopping_bag_rounded,
  'film': Icons.movie_rounded,
  'people': Icons.people_rounded,
  'piggy': Icons.savings_rounded,
  'tag': Icons.sell_rounded,
  'briefcase': Icons.work_rounded,
  'plus': Icons.add_circle_rounded,
  'gift': Icons.card_giftcard_rounded,
  'target': Icons.flag_rounded,
  'school': Icons.school_rounded,
  'pets': Icons.pets_rounded,
  'travel': Icons.flight_rounded,
  'fitness': Icons.fitness_center_rounded,
};

IconData iconFor(String name) => kIconChoices[name] ?? Icons.sell_rounded;

const List<int> kColorChoices = [
  0xFF0E7C5B,
  0xFF2563EB,
  0xFF7C3AED,
  0xFFE07A3F,
  0xFFD6455B,
  0xFFB7791F,
  0xFF3E7CB1,
  0xFF9B5DE5,
  0xFF00A896,
  0xFF6B7280,
];

class IconAvatar extends StatelessWidget {
  const IconAvatar({
    super.key,
    required this.icon,
    required this.colorValue,
    this.size = 44,
  });

  final String icon;
  final int colorValue;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Color(colorValue);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.34),
      ),
      child: Icon(iconFor(icon), color: color, size: size * 0.52),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
      child: Column(
        children: [
          Icon(icon, size: 42, color: muted.withValues(alpha: 0.6)),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, height: 1.4),
          ),
        ],
      ),
    );
  }
}

/// Floating glass bottom bar with a sliding spring indicator and a
/// raised center add button.
class GlassBottomBar extends StatelessWidget {
  const GlassBottomBar({
    super.key,
    required this.index,
    required this.onChanged,
    required this.onAdd,
    required this.items,
    required this.addLabel,
  });

  final int index;
  final ValueChanged<int> onChanged;
  final VoidCallback onAdd;
  final List<(IconData, String)> items; // 4 destinations
  final String addLabel;

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    // Visual slots: 0,1,[add],2,3. Indicator position in slot units.
    final slot = index < 2 ? index : index + 1;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: GlassSurface(
          borderRadius: 32,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: SizedBox(
            height: 62,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final slotWidth = constraints.maxWidth / 5;
                final indicatorStart = isRtl
                    ? constraints.maxWidth - slotWidth * (slot + 1)
                    : slotWidth * slot;
                return Stack(
                  children: [
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutBack,
                      left: indicatorStart + 4,
                      top: 4,
                      width: slotWidth - 8,
                      height: 54,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(26),
                          color: SarftiColors.green.withValues(alpha: 0.14),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < 2; i++)
                          Expanded(child: _item(context, i)),
                        Expanded(
                          child: Center(
                            child: PressScale(
                              onTap: onAdd,
                              semanticLabel: addLabel,
                              child: Container(
                                width: 54,
                                height: 54,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      SarftiColors.green,
                                      SarftiColors.deepGreen,
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Color(0x550E7C5B),
                                      blurRadius: 16,
                                      offset: Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.add_rounded,
                                  color: SarftiColors.cream,
                                  size: 30,
                                ),
                              ),
                            ),
                          ),
                        ),
                        for (var i = 2; i < 4; i++)
                          Expanded(child: _item(context, i)),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int i) {
    final selected = i == index;
    final color = selected
        ? SarftiColors.green
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return PressScale(
      onTap: () => onChanged(i),
      semanticLabel: items[i].$2,
      child: SizedBox(
        height: 62,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(items[i].$1, color: color, size: 24),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                items[i].$2,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Glass segmented control (capsule) used for tabs/filters.
class GlassSegmented extends StatelessWidget {
  const GlassSegmented({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return GlassSurface(
      borderRadius: 999,
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: PressScale(
                onTap: () => onChanged(i),
                semanticLabel: labels[i],
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: i == index ? SarftiColors.green : Colors.transparent,
                  ),
                  child: Text(
                    labels[i],
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: i == index
                          ? SarftiColors.cream
                          : (dark ? Colors.white70 : Colors.black54),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bottom sheet shell with concentric radius and drag handle.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    builder: (context) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.92,
          ),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF151B17) : const Color(0xFFFBF8F0),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: dark ? Colors.white24 : Colors.black12,
                ),
              ),
              Flexible(child: Builder(builder: builder)),
            ],
          ),
        ),
      );
    },
  );
}
