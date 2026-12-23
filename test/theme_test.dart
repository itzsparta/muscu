// test/theme_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muscu/core/theme/app_theme.dart';

double _contrast(Color a, Color b) {
  final double la = a.computeLuminance(), lb = b.computeLuminance();
  return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
}

void main() {
  final ThemeData theme = buildTheme(Brightness.dark);
  final ColorScheme s = theme.colorScheme;

  test('contrastes WCAG AA du thème sombre', () {
    final ButtonStyle filled = theme.filledButtonTheme.style!;
    final Color fill = filled.backgroundColor!.resolve(<WidgetState>{})!;
    expect(_contrast(s.onPrimary, fill), greaterThanOrEqualTo(4.5), reason: 'texte des boutons pleins');
    expect(_contrast(fill, s.surface), greaterThanOrEqualTo(3), reason: 'bouton plein sur le fond');
    expect(_contrast(s.primary, s.surfaceContainer), greaterThanOrEqualTo(4.5), reason: 'texte bleu sur carte');
    final Color hint = theme.inputDecorationTheme.hintStyle!.color!;
    expect(_contrast(Color.alphaBlend(hint, s.surfaceContainerHighest), s.surfaceContainerHighest), greaterThanOrEqualTo(4.5), reason: 'indice des champs');
    expect(_contrast(s.onSurfaceVariant, s.surfaceContainer), greaterThanOrEqualTo(4.5), reason: 'texte secondaire');
  });

  test('cibles tactiles de 48 dp et chiffres tabulaires', () {
    expect(theme.visualDensity, VisualDensity.standard);
    expect(theme.materialTapTargetSize, MaterialTapTargetSize.padded);
    for (final TextStyle? st in <TextStyle?>[theme.textTheme.bodyLarge, theme.textTheme.headlineSmall, theme.textTheme.labelSmall]) {
      expect(st?.fontFeatures, contains(const FontFeature.tabularFigures()));
    }
  });
}
