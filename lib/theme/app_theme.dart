import 'package:flutter/material.dart';

/// The colours of the app: deep water in the dark, shallow water in the light.
class Palette extends ThemeExtension<Palette> {
  /// The page itself.
  final Color water;

  /// The navigation, one step deeper than the page.
  final Color depth;

  /// Surfaces that hold content on the page.
  final Color panel;

  /// Controls and the user's own messages.
  final Color raised;
  final Color line;

  final Color text;
  final Color muted;
  final Color faint;

  final Color accent;
  final Color onAccent;
  final Color danger;
  final Color warning;
  final Color good;

  // Code
  final Color codeKeyword;
  final Color codeString;
  final Color codeNumber;
  final Color codeName;

  const Palette({
    required this.water,
    required this.depth,
    required this.panel,
    required this.raised,
    required this.line,
    required this.text,
    required this.muted,
    required this.faint,
    required this.accent,
    required this.onAccent,
    required this.danger,
    required this.warning,
    required this.good,
    required this.codeKeyword,
    required this.codeString,
    required this.codeNumber,
    required this.codeName,
  });

  static const deep = Palette(
    water: Color(0xFF0C222E),
    depth: Color(0xFF081923),
    panel: Color(0xFF112D3B),
    raised: Color(0xFF1A3D4E),
    line: Color(0xFF26495A),
    text: Color(0xFFEDF4F5),
    muted: Color(0xFFA6BEC7),
    faint: Color(0xFF82A0AC),
    accent: Color(0xFF5ED3C6),
    onAccent: Color(0xFF062523),
    danger: Color(0xFFFF8A78),
    warning: Color(0xFFF3BD57),
    good: Color(0xFF86D893),
    codeKeyword: Color(0xFFFFA08F),
    codeString: Color(0xFFA8DFA0),
    codeNumber: Color(0xFFF3BD57),
    codeName: Color(0xFF7CC7F2),
  );

  static const shallow = Palette(
    water: Color(0xFFF1F6F7),
    depth: Color(0xFFDFEAEC),
    panel: Color(0xFFFFFFFF),
    raised: Color(0xFFE0EBED),
    line: Color(0xFFC3D3D8),
    text: Color(0xFF0C222E),
    muted: Color(0xFF415C68),
    faint: Color(0xFF5B737E),
    accent: Color(0xFF08756E),
    onAccent: Color(0xFFFFFFFF),
    danger: Color(0xFFB93A28),
    warning: Color(0xFF8A5A00),
    good: Color(0xFF26733A),
    codeKeyword: Color(0xFFB03322),
    codeString: Color(0xFF26733A),
    codeNumber: Color(0xFF8A5A00),
    codeName: Color(0xFF14609A),
  );

  @override
  Palette copyWith() => this;

  @override
  Palette lerp(Palette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      water: mix(water, other.water),
      depth: mix(depth, other.depth),
      panel: mix(panel, other.panel),
      raised: mix(raised, other.raised),
      line: mix(line, other.line),
      text: mix(text, other.text),
      muted: mix(muted, other.muted),
      faint: mix(faint, other.faint),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      danger: mix(danger, other.danger),
      warning: mix(warning, other.warning),
      good: mix(good, other.good),
      codeKeyword: mix(codeKeyword, other.codeKeyword),
      codeString: mix(codeString, other.codeString),
      codeNumber: mix(codeNumber, other.codeNumber),
      codeName: mix(codeName, other.codeName),
    );
  }
}

extension PaletteContext on BuildContext {
  Palette get c {
    final theme = Theme.of(this);
    return theme.extension<Palette>() ??
        (theme.brightness == Brightness.dark ? Palette.deep : Palette.shallow);
  }
}

class AppFonts {
  AppFonts._();
  static const display = 'Bricolage Grotesque';
  static const body = 'Instrument Sans';
  static const code = 'JetBrains Mono';

  /// Keeps [code] from joining signs such as -> or // into one shape. Code has
  /// to show each character that is really there.
  static const codeFeatures = [
    FontFeature.disable('calt'),
    FontFeature.disable('liga'),
  ];
}

class AppTheme {
  AppTheme._();

  static final ThemeData dark = _build(Palette.deep, Brightness.dark);
  static final ThemeData light = _build(Palette.shallow, Brightness.light);

  static ThemeData _build(Palette c, Brightness brightness) {
    final base = ThemeData(brightness: brightness, fontFamily: AppFonts.body);
    final control = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    const label = TextStyle(
      fontFamily: AppFonts.body,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 13);
    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      extensions: [c],
      scaffoldBackgroundColor: c.water,
      canvasColor: c.panel,
      dividerColor: c.line,
      dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
      focusColor: c.accent.withValues(alpha: 0.22),
      hoverColor: c.text.withValues(alpha: 0.05),
      splashColor: c.accent.withValues(alpha: 0.12),
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: c.accent,
        onPrimary: c.onAccent,
        secondary: c.raised,
        onSecondary: c.text,
        error: c.danger,
        onError: c.water,
        surface: c.panel,
        onSurface: c.text,
        onSurfaceVariant: c.muted,
        outline: c.line,
        outlineVariant: c.line,
        secondaryContainer: c.raised,
        onSecondaryContainer: c.text,
        surfaceContainerHighest: c.raised,
      ),
      textTheme: base.textTheme.apply(bodyColor: c.text, displayColor: c.text),
      iconTheme: IconThemeData(color: c.muted, size: 20),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          textStyle: label,
          padding: padding,
          shape: control,
          disabledBackgroundColor: c.raised,
          disabledForegroundColor: c.faint,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.text,
          textStyle: label,
          padding: padding,
          shape: control,
          side: BorderSide(color: c.line),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.accent,
          textStyle: label,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          shape: control,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: c.muted, shape: control),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.water,
        hintStyle: TextStyle(color: c.faint, fontSize: 14),
        labelStyle: TextStyle(color: c.muted, fontSize: 14),
        helperStyle: TextStyle(color: c.faint, fontSize: 12),
        helperMaxLines: 3,
        errorMaxLines: 3,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: field(c.line),
        enabledBorder: field(c.line),
        focusedBorder: field(c.accent, 2),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        titleTextStyle: TextStyle(
          fontFamily: AppFonts.display,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: c.text,
        ),
        contentTextStyle: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 14,
          height: 1.5,
          color: c.muted,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.panel,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: c.line,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: c.line),
        ),
        textStyle: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 14,
          color: c.text,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.text,
        actionTextColor: brightness == Brightness.dark
            ? Palette.shallow.accent
            : Palette.deep.accent,
        contentTextStyle: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 14,
          color: c.water,
        ),
        shape: control,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          color: c.text,
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 12,
          color: c.water,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.onAccent : c.muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.accent : c.water,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.accent : c.faint,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.accent,
        inactiveTrackColor: c.line,
        thumbColor: c.accent,
        overlayColor: c.accent.withValues(alpha: 0.16),
        trackHeight: 3,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.accent,
        linearTrackColor: c.line,
        circularTrackColor: Colors.transparent,
      ),
      chipTheme: ChipThemeData(
        shape: control,
        side: BorderSide(color: c.line),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        color: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.accent : c.water,
        ),
        labelStyle: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: WidgetStateColor.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? c.onAccent : c.muted,
          ),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(c.panel),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: c.line),
            ),
          ),
        ),
      ),
      menuButtonTheme: MenuButtonThemeData(
        style: MenuItemButton.styleFrom(
          foregroundColor: c.text,
          textStyle: const TextStyle(fontFamily: AppFonts.body, fontSize: 14),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontFamily: AppFonts.body,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          shape: WidgetStatePropertyAll(control),
          side: WidgetStatePropertyAll(BorderSide(color: c.line)),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? c.accent : c.water,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? c.onAccent : c.muted,
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.depth,
        surfaceTintColor: Colors.transparent,
        indicatorColor: c.water,
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected) ? c.accent : c.muted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: AppFonts.body,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: states.contains(WidgetState.selected) ? c.text : c.muted,
          ),
        ),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: c.depth,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(c.faint.withValues(alpha: 0.5)),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.accent,
        selectionColor: c.accent.withValues(alpha: 0.3),
        selectionHandleColor: c.accent,
      ),
    );
  }
}
