import 'package:flutter/material.dart';

abstract final class AtlasColors {
  static const background = Color(0xFFF2F5FA);
  static const sidebar = Color(0xFFF7F9FD);
  static const surface = Color(0xFFFFFFFF);
  static const elevated = Color(0xFFEBF0F7);
  static const border = Color(0xFFDFE6F0);
  static const outline = Color(0xFFA2AEC0);
  static const text = Color(0xFF182437);
  static const muted = Color(0xFF536178);
  static const accent = Color(0xFF2459C3);
  static const accentSoft = Color(0xFFE6EEFE);
  static const teal = Color(0xFF20685A);
  static const tealSoft = Color(0xFFE6F3EE);
  static const blue = Color(0xFF226888);
  static const amber = Color(0xFF8D5018);
  static const rose = Color(0xFFA4394C);
  static const roseSoft = Color(0xFFFBE9ED);
}

abstract final class AtlasStyle {
  static const controlRadius = 14.0;
  static const panelRadius = 22.0;
  static const dialogRadius = 26.0;
  static const fast = Duration(milliseconds: 120);
  static const easeOut = Cubic(.2, .8, .2, 1);
  static const chromeShadow = [
    BoxShadow(color: Color(0x10182949), blurRadius: 22, offset: Offset(0, 6)),
  ];
}

Color? _controlOverlay(Set<WidgetState> states) {
  if (states.contains(WidgetState.pressed)) {
    return AtlasColors.text.withValues(alpha: .12);
  }
  if (states.contains(WidgetState.focused)) {
    return AtlasColors.accent.withValues(alpha: .09);
  }
  if (states.contains(WidgetState.hovered)) {
    return AtlasColors.text.withValues(alpha: .065);
  }
  return null;
}

ButtonStyle _actionStyle(OutlinedBorder shape) => ButtonStyle(
  shape: WidgetStatePropertyAll(shape),
  minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
  visualDensity: VisualDensity.standard,
  animationDuration: AtlasStyle.fast,
  splashFactory: NoSplash.splashFactory,
  overlayColor: WidgetStateProperty.resolveWith(_controlOverlay),
  backgroundBuilder: (context, states, child) {
    final enabled = !states.contains(WidgetState.disabled);
    final pressed = enabled && states.contains(WidgetState.pressed);
    final hovered = enabled && states.contains(WidgetState.hovered);
    final focused = enabled && states.contains(WidgetState.focused);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final offset = reduceMotion
        ? 0.0
        : pressed
        ? 1.0
        : hovered
        ? -1.0
        : 0.0;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: offset),
          duration: reduceMotion
              ? Duration.zero
              : pressed
              ? const Duration(milliseconds: 85)
              : AtlasStyle.fast,
          curve: AtlasStyle.easeOut,
          child: child,
          builder: (_, value, content) {
            final scale = 1 - .025 * value.clamp(0.0, 1.0);
            return Transform(
              alignment: Alignment.center,
              transformHitTests: false,
              transform: Matrix4.diagonal3Values(scale, scale, 1)
                ..setTranslationRaw(0, value, 0),
              child: content,
            );
          },
        ),
        if (focused)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: shape.copyWith(
                    side: const BorderSide(color: AtlasColors.accent, width: 2),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: shape.copyWith(
                        side: const BorderSide(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  },
);

ThemeData buildAtlasTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AtlasColors.accent,
        surface: AtlasColors.surface,
      ).copyWith(
        primary: AtlasColors.accent,
        onPrimary: Colors.white,
        primaryContainer: AtlasColors.accentSoft,
        onPrimaryContainer: const Color(0xFF183E88),
        secondary: AtlasColors.teal,
        onSecondary: Colors.white,
        secondaryContainer: AtlasColors.accentSoft,
        onSecondaryContainer: const Color(0xFF183E88),
        tertiary: AtlasColors.amber,
        onSurface: AtlasColors.text,
        onSurfaceVariant: AtlasColors.muted,
        surfaceDim: AtlasColors.elevated,
        surfaceContainerLowest: AtlasColors.surface,
        surfaceContainerLow: AtlasColors.sidebar,
        surfaceContainer: AtlasColors.background,
        surfaceContainerHigh: AtlasColors.elevated,
        surfaceContainerHighest: AtlasColors.elevated,
        outline: AtlasColors.outline,
        outlineVariant: AtlasColors.border,
        error: AtlasColors.rose,
        errorContainer: AtlasColors.roseSoft,
        onErrorContainer: AtlasColors.rose,
      );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AtlasColors.background,
    fontFamilyFallback: const [
      'Microsoft YaHei UI',
      'Microsoft YaHei',
      'Noto Sans CJK SC',
      'sans-serif',
    ],
    splashFactory: NoSplash.splashFactory,
    hoverColor: AtlasColors.accent.withValues(alpha: .055),
    focusColor: AtlasColors.accent.withValues(alpha: .12),
    highlightColor: AtlasColors.accent.withValues(alpha: .10),
  );
  final radius = BorderRadius.circular(AtlasStyle.controlRadius);
  final shape = RoundedRectangleBorder(borderRadius: radius);
  final action = _actionStyle(shape);
  final input = OutlineInputBorder(
    borderRadius: radius,
    borderSide: const BorderSide(color: AtlasColors.border),
  );
  return base.copyWith(
    textTheme: base.textTheme
        .copyWith(
          headlineLarge: const TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w700,
            height: 1.2,
            letterSpacing: -1.1,
          ),
          headlineMedium: const TextStyle(
            fontSize: 29,
            fontWeight: FontWeight.w700,
            height: 1.25,
            letterSpacing: -.65,
          ),
          headlineSmall: const TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w600,
            height: 1.3,
            letterSpacing: -.3,
          ),
          titleLarge: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
          titleMedium: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            height: 1.45,
          ),
          bodyLarge: const TextStyle(fontSize: 15, height: 1.65),
          bodyMedium: const TextStyle(fontSize: 14, height: 1.55),
          labelLarge: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        )
        .apply(bodyColor: AtlasColors.text, displayColor: AtlasColors.text)
        .copyWith(
          bodySmall: base.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            height: 1.55,
            color: AtlasColors.muted,
          ),
        ),
    cardTheme: CardThemeData(
      color: AtlasColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AtlasStyle.panelRadius),
        side: const BorderSide(color: AtlasColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: AtlasColors.surface,
      hoverColor: AtlasColors.accent.withValues(alpha: .035),
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      hintStyle: const TextStyle(color: AtlasColors.muted, fontSize: 13),
      labelStyle: const TextStyle(color: AtlasColors.muted, fontSize: 13),
      border: input,
      enabledBorder: input,
      focusedBorder: input.copyWith(
        borderSide: const BorderSide(color: AtlasColors.accent, width: 2),
      ),
      errorBorder: input.copyWith(
        borderSide: const BorderSide(color: AtlasColors.rose),
      ),
      focusedErrorBorder: input.copyWith(
        borderSide: const BorderSide(color: AtlasColors.rose, width: 2),
      ),
      prefixIconColor: AtlasColors.muted,
      suffixIconColor: AtlasColors.muted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: action.copyWith(
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: action.copyWith(
        backgroundColor: const WidgetStatePropertyAll(AtlasColors.surface),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? AtlasColors.outline
              : AtlasColors.text,
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
        side: const WidgetStatePropertyAll(
          BorderSide(color: AtlasColors.border),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: action),
    iconButtonTheme: IconButtonThemeData(
      style: _actionStyle(const CircleBorder()),
    ),
    appBarTheme: const AppBarThemeData(
      backgroundColor: AtlasColors.sidebar,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 12,
      titleTextStyle: TextStyle(
        color: AtlasColors.text,
        fontSize: 17,
        fontWeight: FontWeight.w600,
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: AtlasColors.border,
      thickness: 1,
      space: 1,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AtlasColors.surface,
      surfaceTintColor: Colors.transparent,
      height: 64,
      indicatorColor: AtlasColors.accentSoft,
      indicatorShape: RoundedRectangleBorder(borderRadius: radius),
      overlayColor: WidgetStateProperty.resolveWith(_controlOverlay),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w600
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? AtlasColors.accent
              : AtlasColors.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 21,
          color: states.contains(WidgetState.selected)
              ? AtlasColors.accent
              : AtlasColors.muted,
        ),
      ),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: AtlasColors.sidebar,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(
          right: Radius.circular(AtlasStyle.dialogRadius),
        ),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: AtlasColors.surface,
      selectedColor: AtlasColors.accentSoft,
      checkmarkColor: AtlasColors.accent,
      side: const BorderSide(color: AtlasColors.border),
      labelStyle: const TextStyle(fontSize: 12, color: AtlasColors.text),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      shape: const StadiumBorder(),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style:
          SegmentedButton.styleFrom(
            backgroundColor: AtlasColors.elevated,
            selectedBackgroundColor: AtlasColors.accentSoft,
            selectedForegroundColor: AtlasColors.accent,
            foregroundColor: AtlasColors.muted,
            side: const BorderSide(color: AtlasColors.border),
            shape: shape,
          ).copyWith(
            overlayColor: WidgetStateProperty.resolveWith(_controlOverlay),
          ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AtlasColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AtlasStyle.dialogRadius),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AtlasColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AtlasStyle.dialogRadius),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AtlasColors.text,
      contentTextStyle: const TextStyle(color: AtlasColors.surface),
      shape: shape,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: AtlasColors.muted,
      shape: shape,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: const BorderSide(color: AtlasColors.outline, width: 1.35),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AtlasColors.accent,
      linearTrackColor: AtlasColors.elevated,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: AtlasColors.accent,
      unselectedLabelColor: AtlasColors.muted,
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicator: ShapeDecoration(color: AtlasColors.accentSoft, shape: shape),
      labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      unselectedLabelStyle: const TextStyle(fontSize: 13),
      overlayColor: WidgetStateProperty.resolveWith(_controlOverlay),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(
        AtlasColors.muted.withValues(alpha: .30),
      ),
      radius: const Radius.circular(5),
      thickness: const WidgetStatePropertyAll(5),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: AtlasColors.text,
        borderRadius: BorderRadius.circular(9),
      ),
      textStyle: const TextStyle(color: AtlasColors.surface, fontSize: 12),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AtlasColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: shape,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: AtlasColors.accent,
      selectionColor: AtlasColors.accent.withValues(alpha: .18),
      selectionHandleColor: AtlasColors.accent,
    ),
  );
}
