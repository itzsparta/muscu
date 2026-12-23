// lib/core/router/app_router.dart
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/exercises/presentation/screens/exercise_detail_screen.dart';
import '../../features/exercises/presentation/screens/exercises_screen.dart';
import '../../features/history/presentation/screens/history_screen.dart';
import '../../features/history/presentation/screens/workout_detail_screen.dart';
import '../../features/routines/presentation/screens/routine_edit_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/stats/presentation/screens/stats_screen.dart';
import '../../features/workout/presentation/screens/session_home_screen.dart';
import '../../features/workout/presentation/screens/workout_screen.dart';
import 'home_shell.dart';

part 'app_router.g.dart';

final GlobalKey<NavigatorState> _rootKey = GlobalKey<NavigatorState>();

@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: '/seance',
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (BuildContext context, GoRouterState state, StatefulNavigationShell shell) => HomeShell(shell: shell),
        branches: <StatefulShellBranch>[
          StatefulShellBranch(routes: <RouteBase>[
            GoRoute(path: '/seance', builder: (BuildContext context, GoRouterState state) => const SessionHomeScreen()),
          ]),
          StatefulShellBranch(routes: <RouteBase>[
            GoRoute(path: '/historique', builder: (BuildContext context, GoRouterState state) => const HistoryScreen()),
          ]),
          StatefulShellBranch(routes: <RouteBase>[
            GoRoute(path: '/exercices', builder: (BuildContext context, GoRouterState state) => const ExercisesScreen()),
          ]),
          StatefulShellBranch(routes: <RouteBase>[
            GoRoute(path: '/stats', builder: (BuildContext context, GoRouterState state) => const StatsScreen()),
          ]),
          StatefulShellBranch(routes: <RouteBase>[
            GoRoute(path: '/reglages', builder: (BuildContext context, GoRouterState state) => const SettingsScreen()),
          ]),
        ],
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/workout/:id',
        builder: (BuildContext context, GoRouterState state) => WorkoutScreen(workoutId: state.pathParameters['id'] ?? ''),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/history/:id',
        builder: (BuildContext context, GoRouterState state) => WorkoutDetailScreen(workoutId: state.pathParameters['id'] ?? ''),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/exercise/:id',
        builder: (BuildContext context, GoRouterState state) => ExerciseDetailScreen(exerciseId: state.pathParameters['id'] ?? ''),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/pick-exercise',
        builder: (BuildContext context, GoRouterState state) => const ExercisesScreen(pick: true),
      ),
      GoRoute(
        parentNavigatorKey: _rootKey,
        path: '/routine/edit',
        builder: (BuildContext context, GoRouterState state) => RoutineEditScreen(
          routineId: state.uri.queryParameters['id'],
          copyFromId: state.uri.queryParameters['copy'],
        ),
      ),
    ],
  );
}
