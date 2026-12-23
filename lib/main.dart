// lib/main.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'core/notifications/rest_notifications.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/workout/presentation/providers/rest_timer.dart';
import 'features/settings/presentation/providers/sync_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');
  runApp(const ProviderScope(child: MuscuApp()));
  // Après le premier affichage : une erreur de plugin ne doit pas laisser un écran blanc.
  try {
    await RestNotifications.init(onAction: restActionInBackground);
  } on Object catch (e) {
    debugPrint('Notifications indisponibles : $e');
  }
}

class MuscuApp extends ConsumerStatefulWidget {
  const MuscuApp({super.key});

  @override
  ConsumerState<MuscuApp> createState() => _MuscuAppState();
}

class _MuscuAppState extends ConsumerState<MuscuApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Synchro au retour dans l'app (en plus du réseau retrouvé et des écritures).
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(syncControllerProvider.notifier).syncNow(),
      // Clavier ouvert au moment de quitter : au retour, Android peut laisser sa place réservée (rectangle noir). On le ferme avant.
      onHide: () => FocusManager.instance.primaryFocus?.unfocus(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(syncControllerProvider);
    return MaterialApp.router(
      title: 'Muscu',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ThemeMode.dark,
      routerConfig: ref.watch(appRouterProvider),
      builder: (BuildContext context, Widget? child) => _KeyboardGhostGuard(child: child ?? const SizedBox.shrink()),
    );
  }
}

/// Sans champ de saisie actif, il n'y a pas de clavier : on ignore une hauteur de clavier restée
/// après un retour dans l'app (sinon l'écran se coupe au-dessus d'un rectangle noir).
class _KeyboardGhostGuard extends StatefulWidget {
  const _KeyboardGhostGuard({required this.child});

  final Widget child;

  @override
  State<_KeyboardGhostGuard> createState() => _KeyboardGhostGuardState();
}

class _KeyboardGhostGuardState extends State<_KeyboardGhostGuard> {
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
    _onFocus();
  }

  void _onFocus() {
    final FocusNode? node = FocusManager.instance.primaryFocus;
    final bool editing = node != null && node is! FocusScopeNode;
    if (editing != _editing && mounted) setState(() => _editing = editing);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    if (_editing || mq.viewInsets.bottom == 0) return widget.child;
    return MediaQuery(
      data: mq.copyWith(viewInsets: mq.viewInsets.copyWith(bottom: 0)),
      child: widget.child,
    );
  }
}
