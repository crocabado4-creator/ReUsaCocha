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
    primary: const Color(0xFF006957),
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFD1FAE5),
    onPrimaryContainer: const Color(0xFF043927),
    secondary: const Color(0xFF3730A3),
    secondaryContainer: const Color(0xFFE0E7FF),
    onSecondaryContainer: const Color(0xFF1E1B4B),
    tertiary: const Color(0xFFB45309),
    surface: marketplaceCream,
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: const Color(0xFFF6FBF8),
    surfaceContainer: const Color(0xFFEAF3EF),
    onSurface: marketplaceInk,
    onSurfaceVariant: const Color(0xFF1E3A32),
    outline: const Color(0xFF47695E),
    outlineVariant: const Color(0xFFB5D2C6),
    error: const Color(0xFFBE123C),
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
        TargetPlatform.android: _MarketplacePageTransitionsBuilder(),
        TargetPlatform.iOS: _MarketplacePageTransitionsBuilder(),
        TargetPlatform.windows: _MarketplacePageTransitionsBuilder(),
        TargetPlatform.linux: _MarketplacePageTransitionsBuilder(),
        TargetPlatform.macOS: _MarketplacePageTransitionsBuilder(),
        TargetPlatform.fuchsia: _MarketplacePageTransitionsBuilder(),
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
      side: BorderSide(color: colors.outline, width: 1.1),
      backgroundColor: Colors.white,
      selectedColor: colors.primaryContainer,
      secondarySelectedColor: colors.primaryContainer,
      checkmarkColor: colors.onPrimaryContainer,
      labelStyle: const TextStyle(
        color: marketplaceInk,
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
      ),
      secondaryLabelStyle: TextStyle(
        color: colors.onPrimaryContainer,
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
      ),
    ),
    textTheme: base.textTheme.copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        color: marketplaceInk,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      headlineSmall: base.textTheme.headlineSmall?.copyWith(
        color: marketplaceInk,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        color: marketplaceInk,
        fontWeight: FontWeight.w800,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        color: marketplaceInk,
        fontSize: 16.5,
        fontWeight: FontWeight.w700,
      ),
      titleSmall: base.textTheme.titleSmall?.copyWith(
        color: marketplaceInk,
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
      ),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(
        color: marketplaceInk,
        fontSize: 16,
        height: 1.4,
        fontWeight: FontWeight.w500,
      ),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(
        color: marketplaceInk,
        fontSize: 14.5,
        height: 1.4,
        fontWeight: FontWeight.w500,
      ),
      bodySmall: base.textTheme.bodySmall?.copyWith(
        color: const Color(0xFF1E3A32),
        fontSize: 13,
        height: 1.35,
        fontWeight: FontWeight.w500,
      ),
      labelLarge: base.textTheme.labelLarge?.copyWith(
        color: marketplaceInk,
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
      ),
      labelMedium: base.textTheme.labelMedium?.copyWith(
        color: const Color(0xFF17332B),
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
      ),
      labelSmall: base.textTheme.labelSmall?.copyWith(
        color: const Color(0xFF17332B),
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      labelStyle: const TextStyle(
        color: Color(0xFF1E3A32),
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
      floatingLabelStyle: TextStyle(
        color: colors.primary,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
      hintStyle: const TextStyle(
        color: Color(0xFF36554B),
        fontSize: 14.5,
        fontWeight: FontWeight.w500,
      ),
      helperStyle: const TextStyle(
        color: Color(0xFF1E3A32),
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
      ),
      errorStyle: TextStyle(
        color: colors.error,
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
      ),
      prefixIconColor: const Color(0xFF1E3A32),
      suffixIconColor: const Color(0xFF1E3A32),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.outline, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: colors.primary, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: corners,
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: marketplaceEvergreen,
        shape: corners,
        side: BorderSide(color: colors.outline, width: 1.25),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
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

class _MarketplacePageTransitionsBuilder extends PageTransitionsBuilder {
  const _MarketplacePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.035),
          end: Offset.zero,
        ).animate(curved),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.985, end: 1.0).animate(curved),
          child: child,
        ),
      ),
    );
  }
}

class AnimatedEntrance extends StatelessWidget {
  const AnimatedEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.offsetY = 16,
  });

  final Widget child;
  final int index;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    final disabled = MediaQuery.disableAnimationsOf(context);
    if (disabled) return child;
    final ms = 260 + (index.clamp(0, 8) * 38);
    return TweenAnimationBuilder<double>(
      duration: Duration(milliseconds: ms),
      curve: Curves.easeOutCubic,
      tween: Tween(begin: 0.0, end: 1.0),
      builder: (context, value, widgetChild) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * offsetY),
          child: Transform.scale(
            scale: 0.968 + (0.032 * value),
            child: widgetChild,
          ),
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
        : const Duration(milliseconds: 200);
    final outline =
        widget.borderColor ?? Theme.of(context).colorScheme.outlineVariant;
    final glow = widget.glowColor ?? marketplaceTeal;
    final scale = _pressed ? 0.98 : (_hovered ? 1.022 : 1.0);
    final liftY = _pressed ? 1.0 : (_hovered ? -3.0 : 0.0);

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, liftY, 0),
        child: AnimatedScale(
          scale: scale,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              gradient: _hovered
                  ? LinearGradient(
                      colors: [
                        Colors.white,
                        glow.withValues(alpha: .04),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              color: _hovered ? null : Colors.white,
              borderRadius: BorderRadius.circular(widget.borderRadius),
              border: Border.all(
                color: _hovered ? glow.withValues(alpha: .68) : outline,
                width: _hovered ? 1.6 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: glow.withValues(alpha: _hovered ? .22 : .06),
                  blurRadius: _hovered ? 26 : 14,
                  offset: Offset(0, _hovered ? 10 : 5),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onTap,
                splashColor: glow.withValues(alpha: .12),
                highlightColor: glow.withValues(alpha: .06),
                onHighlightChanged: (active) =>
                    setState(() => _pressed = active),
                child: widget.child,
              ),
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
