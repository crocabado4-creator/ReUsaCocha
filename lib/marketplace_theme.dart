import 'package:flutter/material.dart';

const marketplaceEvergreen = Color(0xFF064E3B);
const marketplaceTeal = Color(0xFF007965);
const marketplaceMint = Color(0xFF10B981);
const marketplaceCream = Color(0xFFF0F7F4);
const marketplaceInk = Color(0xFF0F2922);
const marketplaceAmber = Color(0xFFD97706);
const marketplaceGold = Color(0xFFF59E0B);
const marketplaceIndigo = Color(0xFF4F46E5);
const marketplaceCrimson = Color(0xFFE11D48);
const marketplaceViolet = Color(0xFF7C3AED);

(IconData, Color) categoryStyle(String? category) => switch (category) {
  'Herramientas' => (Icons.handyman_rounded, marketplaceAmber),
  'Electrónica' => (Icons.devices_rounded, marketplaceIndigo),
  'Electrodomésticos' => (Icons.kitchen_rounded, marketplaceTeal),
  _ => (Icons.category_rounded, marketplaceViolet),
};

ThemeData marketplaceTheme() {
  final colors = ColorScheme.fromSeed(seedColor: marketplaceTeal).copyWith(
    primary: marketplaceTeal,
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFD1FAE5),
    onPrimaryContainer: marketplaceEvergreen,
    secondary: marketplaceIndigo,
    secondaryContainer: const Color(0xFFE0E7FF),
    tertiary: marketplaceAmber,
    surface: marketplaceCream,
    surfaceContainerLowest: Colors.white,
    onSurface: marketplaceInk,
    outlineVariant: const Color(0xFFCDE2D9),
    error: marketplaceCrimson,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: marketplaceCream,
  );
  final corners = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
  );
  return base.copyWith(
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
      },
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: marketplaceInk,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 2,
      centerTitle: false,
      titleTextStyle: const TextStyle(
        color: marketplaceInk,
        fontSize: 20,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
      ),
      shape: Border(
        bottom: BorderSide(color: colors.outlineVariant.withValues(alpha: .7)),
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .85)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: BorderSide(color: colors.outlineVariant),
      selectedColor: colors.primaryContainer,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600),
    ),
    textTheme: base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      headlineSmall: base.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: marketplaceTeal, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: corners,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: corners,
        side: BorderSide(color: colors.outlineVariant),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: marketplaceTeal,
      foregroundColor: Colors.white,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: marketplaceInk,
      contentTextStyle: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

class AnimatedEntrance extends StatelessWidget {
  const AnimatedEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.offsetY = 14,
  });

  final Widget child;
  final int index;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (disabled) return child;
    final ms = (240 + (index.clamp(0, 8) * 35));
    return TweenAnimationBuilder<double>(
      duration: Duration(milliseconds: ms),
      curve: Curves.easeOutCubic,
      tween: Tween(begin: 0.0, end: 1.0),
      builder: (context, value, widgetChild) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * offsetY),
          child: widgetChild,
        ),
      ),
      child: child,
    );
  }
}

class HoverScaleCard extends StatefulWidget {
  const HoverScaleCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = 20,
    this.borderColor,
    this.glowColor,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double borderRadius;
  final Color? borderColor;
  final Color? glowColor;

  @override
  State<HoverScaleCard> createState() => _HoverScaleCardState();
}

class _HoverScaleCardState extends State<HoverScaleCard> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disabled = MediaQuery.disableAnimationsOf(context);
    final duration = disabled
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final outline =
        widget.borderColor ?? Theme.of(context).colorScheme.outlineVariant;
    final glow = widget.glowColor ?? marketplaceTeal;
    final scale = _pressed ? 0.985 : (_hovered ? 1.018 : 1.0);

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: scale,
        duration: duration,
        curve: Curves.easeOutCubic,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(
              color: _hovered ? glow.withValues(alpha: .6) : outline,
              width: _hovered ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: glow.withValues(alpha: _hovered ? .16 : .05),
                blurRadius: _hovered ? 22 : 12,
                offset: Offset(0, _hovered ? 8 : 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              onHighlightChanged: (active) => setState(() => _pressed = active),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class MarketplaceNotice extends StatelessWidget {
  const MarketplaceNotice({
    super.key,
    required this.title,
    this.description,
    this.icon = Icons.info_outline,
    this.loading = false,
    this.actions = const [],
  });

  final String title;
  final String? description;
  final IconData icon;
  final bool loading;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedEntrance(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: theme.colorScheme.outlineVariant),
              boxShadow: [
                BoxShadow(
                  color: marketplaceEvergreen.withValues(alpha: .06),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 58,
                  height: 58,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        theme.colorScheme.primaryContainer,
                        marketplaceMint.withValues(alpha: .28),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: loading
                      ? const SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : Icon(icon, color: theme.colorScheme.onPrimaryContainer),
                ),
                const SizedBox(height: 14),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    title,
                    style: theme.textTheme.titleLarge,
                    textAlign: TextAlign.center,
                  ),
                ),
                if (description case final detail?) ...[
                  const SizedBox(height: 6),
                  Text(
                    detail,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: actions,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
