// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'strength_rows.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Séries validées des séances terminées avec leur exercice, pour la progression de force
/// (détail d'exercice, carte Force de l'onglet Stats). Échauffements et séries dégressives écartés plus loin.

@ProviderFor(strengthRows)
final strengthRowsProvider = StrengthRowsProvider._();

/// Séries validées des séances terminées avec leur exercice, pour la progression de force
/// (détail d'exercice, carte Force de l'onglet Stats). Échauffements et séries dégressives écartés plus loin.

final class StrengthRowsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<StatRow>>,
          List<StatRow>,
          FutureOr<List<StatRow>>
        >
    with $FutureModifier<List<StatRow>>, $FutureProvider<List<StatRow>> {
  /// Séries validées des séances terminées avec leur exercice, pour la progression de force
  /// (détail d'exercice, carte Force de l'onglet Stats). Échauffements et séries dégressives écartés plus loin.
  StrengthRowsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'strengthRowsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$strengthRowsHash();

  @$internal
  @override
  $FutureProviderElement<List<StatRow>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<StatRow>> create(Ref ref) {
    return strengthRows(ref);
  }
}

String _$strengthRowsHash() => r'08395299c0f2143bf62bc5b524bae2d4040abb25';
