// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'rest_timer.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(RestTimer)
final restTimerProvider = RestTimerProvider._();

final class RestTimerProvider extends $NotifierProvider<RestTimer, RestState> {
  RestTimerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'restTimerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$restTimerHash();

  @$internal
  @override
  RestTimer create() => RestTimer();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RestState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RestState>(value),
    );
  }
}

String _$restTimerHash() => r'44ee5cdf3e30918b129326b8d30b70e0f37adcd6';

abstract class _$RestTimer extends $Notifier<RestState> {
  RestState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<RestState, RestState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<RestState, RestState>,
              RestState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
