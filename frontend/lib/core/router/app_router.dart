import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_models.dart';
import '../auth/auth_provider.dart';
import '../../features/account/screens/account_settings_screen.dart';
import '../../features/admin/screens/admin_members_screen.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/register_screen.dart';
import '../../features/authority/screens/authority_home_shell.dart';
import '../../features/authority/screens/authority_report_details_screen.dart';
import '../../features/citizen/screens/citizen_home_shell.dart';
import '../../features/citizen/screens/report_details_screen.dart';
import '../../features/citizen/screens/report_issue_screen.dart';

GoRouter createAppRouter(
  AuthProvider authProvider, {
  bool disableNetworkTiles = false,
}) {
  return GoRouter(
    initialLocation: '/login',
    refreshListenable: authProvider,
    redirect: (BuildContext context, GoRouterState state) {
      if (!authProvider.isInitialized) {
        return null;
      }

      final location = state.matchedLocation;
      final isAuthRoute = location == '/login' || location == '/register';

      if (!authProvider.isAuthenticated) {
        return isAuthRoute ? null : '/login';
      }

      final role = authProvider.user!.role;
      final home = role.homeRoute;

      if (isAuthRoute) {
        return home;
      }

      if (location.startsWith('/citizen') && role != UserRole.citizen) {
        return home;
      }
      if (location.startsWith('/authority') && role != UserRole.authority) {
        return home;
      }
      if (location.startsWith('/admin') && role != UserRole.admin) {
        return home;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => LoginScreen(
          initialNotice: state.extra is String ? state.extra as String : null,
        ),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/citizen',
        builder: (context, state) => CitizenHomeShell(
          disableNetworkTiles: disableNetworkTiles,
        ),
      ),
      GoRoute(
        path: '/citizen/report',
        builder: (context, state) => ReportIssueScreen(
          disableNetworkTiles: disableNetworkTiles,
        ),
      ),
      GoRoute(
        path: '/citizen/reports/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          return ReportDetailsScreen(
            reportId: id,
            disableNetworkTiles: disableNetworkTiles,
          );
        },
      ),
      GoRoute(
        path: '/authority',
        builder: (context, state) => AuthorityHomeShell(
          disableNetworkTiles: disableNetworkTiles,
        ),
      ),
      GoRoute(
        path: '/authority/reports/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          return AuthorityReportDetailsScreen(
            reportId: id,
            disableNetworkTiles: disableNetworkTiles,
          );
        },
      ),
      GoRoute(
        path: '/admin/members',
        builder: (context, state) => const AdminMembersScreen(),
      ),
      GoRoute(
        path: '/account',
        builder: (context, state) => const AccountSettingsScreen(),
      ),
    ],
  );
}
