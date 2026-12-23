// lib/core/theme/app_theme.dart
import 'package:material_ui/material_ui.dart';

const Color _kSeed = Color(0xFF1E6FE8);

/// Vert « série validée », lisible sur fond sombre comme clair.
const Color kDoneColor = Color(0xFF2FBF71);

/// Trophée des records battus.
const Color kRecordColor = Color(0xFFF5B301);

const double kRadius = 16;

/// Couleurs des groupes de superset (A, B, C…).
const List<Color> kSupersetColors = <Color>[Color(0xFFFF9F43), Color(0xFFB980FF), Color(0xFF2FD3C6), Color(0xFFFF6B8B)];

Color supersetColor(int group) => kSupersetColors[group % kSupersetColors.length];

/// Bouton plein des confirmations destructives (supprimer, abandonner) : rouge, pas le bleu des actions normales.
ButtonStyle dangerFilled(ColorScheme s) => FilledButton.styleFrom(backgroundColor: s.error, foregroundColor: s.onError);

ThemeData buildTheme(Brightness brightness) {
  final bool dark = brightness == Brightness.dark;
  ColorScheme scheme = ColorScheme.fromSeed(
    seedColor: _kSeed,
    brightness: brightness,
    // fidelity garde un bleu franc au lieu du ton désaturé par défaut.
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );
  if (dark) {
    // Surfaces quasi neutres : le bleu reste un accent, le fond n'est pas teinté.
    scheme = scheme.copyWith(
      // Le ton sombre généré est un bleu pastel ; on garde un bleu vif avec texte blanc.
      primary: const Color(0xFF3D8BFF),
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFF14397A),
      onPrimaryContainer: const Color(0xFFD8E6FF),
      surface: const Color(0xFF0F1013),
      surfaceContainerLowest: const Color(0xFF0A0B0D),
      surfaceContainerLow: const Color(0xFF15171B),
      surfaceContainer: const Color(0xFF1A1C21),
      surfaceContainerHigh: const Color(0xFF22252B),
      surfaceContainerHighest: const Color(0xFF2B2F36),
      outlineVariant: const Color(0xFF33373F),
    );
  }

  final ThemeData base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness);
  // ThemeData ne fusionne les tailles de police qu'au moment de Theme.of : on les fusionne ici pour que les styles des composants aient une taille.
  // Chiffres à chasse fixe partout (saisies, minuteur, stats) : une charge ou un chrono ne « saute » pas quand un chiffre change.
  const TextStyle tnum = TextStyle(fontFeatures: <FontFeature>[FontFeature.tabularFigures()]);
  final TextTheme t = Typography.material2021(platform: TargetPlatform.android).englishLike
      .merge(base.textTheme)
      .merge(
        const TextTheme(
          displayLarge: tnum,
          displayMedium: tnum,
          displaySmall: tnum,
          headlineLarge: tnum,
          headlineMedium: tnum,
          headlineSmall: tnum,
          titleLarge: tnum,
          titleMedium: tnum,
          titleSmall: tnum,
          bodyLarge: tnum,
          bodyMedium: tnum,
          bodySmall: tnum,
          labelLarge: tnum,
          labelMedium: tnum,
          labelSmall: tnum,
        ),
      );
  final TextTheme text = t.copyWith(
    headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
    headlineSmall: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
    titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    labelLarge: t.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    labelSmall: t.labelSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.8),
  );
  final RoundedRectangleBorder buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  // Bordure « soulignée » : le libellé flottant reste dans le fond du champ (en contour, il chevauchait le bord haut).
  final UnderlineInputBorder noBorder = UnderlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none);

  return base.copyWith(
    // Densité standard : en compact, les IconButton, puces et cases tombent à 40 dp de cible (au lieu de 48), trop petit en salle.
    visualDensity: VisualDensity.standard,
    scaffoldBackgroundColor: scheme.surface,
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.headlineSmall?.copyWith(color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainer,
      margin: const EdgeInsets.symmetric(vertical: 5),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
      titleTextStyle: text.titleMedium?.copyWith(color: scheme.onSurface),
      subtitleTextStyle: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        // Fond un ton plus profond que primary : texte blanc à 4,7:1 (AA) au lieu de 3,3:1.
        backgroundColor: dark ? _kSeed : null,
        minimumSize: const Size(64, 50),
        shape: buttonShape,
        textStyle: text.labelLarge?.copyWith(fontSize: 16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: buttonShape,
        side: BorderSide(color: scheme.outlineVariant),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: buttonShape, textStyle: text.labelLarge),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      // 6 dp sur les côtés : à 12, le champ KG d'une série coupait « 102,5 » en « 102, » sur un téléphone de 384 dp.
      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      border: noBorder,
      enabledBorder: noBorder,
      focusedBorder: noBorder.copyWith(borderSide: BorderSide(color: scheme.primary, width: 1.5)),
      // Les indices affichent la charge et les reps de la dernière fois : 5:1 sur le fond du champ (0,6 donnait 3,9:1).
      hintStyle: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.75)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      elevation: 0,
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primary.withValues(alpha: 0.22),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (Set<WidgetState> s) => text.labelMedium?.copyWith(
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (Set<WidgetState> s) => IconThemeData(color: s.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      // Puce choisie bordée de primary : le fond teinté seul ne se distingue qu'à 1,4:1 de la carte.
      side: WidgetStateBorderSide.resolveWith(
        (Set<WidgetState> s) => s.contains(WidgetState.selected) ? BorderSide(color: scheme.primary, width: 1.5) : BorderSide(color: scheme.outlineVariant),
      ),
      backgroundColor: scheme.surfaceContainer,
      selectedColor: scheme.primary.withValues(alpha: 0.22),
      labelStyle: text.labelLarge,
      showCheckmark: false,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 0.6),
    progressIndicatorTheme: ProgressIndicatorThemeData(linearTrackColor: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(4)),
  );
}
