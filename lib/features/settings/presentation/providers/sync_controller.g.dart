// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sync_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Synchro automatique : au lancement, au retour du réseau, 5 s après une écriture à pousser, et toutes les 10 min.

@ProviderFor(SyncController)
final syncControllerProvider = SyncControllerProvider._();

/// Synchro automatique : au lancement, au retour du réseau, 5 s après une écriture à pousser, et toutes les 10 min.
final class SyncControllerProvider
    extends $NotifierProvider<SyncController, SyncState> {
  /// Synchro automatique : au lancement, au retour du réseau, 5 s après une écriture à pousser, et toutes les 10 min.
  SyncControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'syncControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$syncControllerHash();

  @$internal
  @override
  SyncController create() => SyncController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SyncState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SyncState>(value),
    );
  }
}

String _$syncControllerHash() => r'f8d8544fb37d280c083769b72da8e2116af8e796';

/// Synchro automatique : au lancement, au retour du réseau, 5 s après une écriture à pousser, et toutes les 10 min.

abstract class _$SyncController extends $Notifier<SyncState> {
  SyncState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SyncState, SyncState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SyncState, SyncState>,
              SyncState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(health)
final healthProvider = HealthProvider._();

final class HealthProvider
    extends
        $FunctionalProvider<
          AsyncValue<HealthLoad>,
          HealthLoad,
          FutureOr<HealthLoad>
        >
    with $FutureModifier<HealthLoad>, $FutureProvider<HealthLoad> {
  HealthProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'healthProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$healthHash();

  @$internal
  @override
  $FutureProviderElement<HealthLoad> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<HealthLoad> create(Ref ref) {
    return health(ref);
  }
}

String _$healthHash() => r'37f1cbffaf781dc5ffdf9a1866ecea62f3e5cda0';
