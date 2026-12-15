import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../network/internet_check_service.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/claims/claims_realtime_sync.dart';
import '../../features/claims/claims_repository.dart';
import '../../features/notifications/notification_center_screen.dart';
import '../../features/policies/policies_repository.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../features/auth/staff_blocked_screen.dart';
import '../../features/assistance/screens/assistance_screen.dart';
import '../../features/claims/claim_detail_screen.dart';
import '../../features/claims/claims_list_screen.dart';
import '../../features/claims/wizard/claim_wizard_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/policies/contracts_list_screen.dart';
import '../../features/policies/policy_detail_screen.dart';
import '../../features/policies/policy_form_screen.dart';
import '../../features/profile/profile_screen.dart';

// Distinct navigator keys prevent duplicate key reservations across branches.
final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
final _accueilNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'accueil');
final _contratsNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'contrats');
final _sinistresNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'sinistres');
final _assistanceNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'assistance');
final _profilNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'profil');

// Provides the application router with auth guards and five-tab navigation.
final appRouterProvider = Provider<GoRouter>((ref) {
  final authNotifier = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, __) {
    authNotifier.value += 1;
  });
  ref.onDispose(authNotifier.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/accueil',
    refreshListenable: authNotifier,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      final location = state.matchedLocation;
      final isAuthRoute = location == '/login' ||
          location == '/register' ||
          location == '/forgot-password';

      if (authState.status == AuthStatus.loading) {
        return null;
      }

      if (authState.status == AuthStatus.unauthenticated) {
        return isAuthRoute ? null : '/login';
      }

      if (authState.isStaffBlocked) {
        return location == '/staff-blocked' ? null : '/staff-blocked';
      }

      if (isAuthRoute || location == '/staff-blocked') {
        return '/accueil';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/staff-blocked',
        builder: (context, state) => const StaffBlockedScreen(),
      ),
      GoRoute(
        path: '/notifications',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const NotificationCenterScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _MainShellScaffold(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            navigatorKey: _accueilNavigatorKey,
            routes: [
              GoRoute(
                path: '/accueil',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _contratsNavigatorKey,
            routes: [
              GoRoute(
                path: '/contrats',
                builder: (context, state) => const ContractsListScreen(),
                routes: [
                  GoRoute(
                    path: 'nouveau',
                    builder: (context, state) => const PolicyFormScreen(),
                  ),
                  GoRoute(
                    path: ':id',
                    builder: (context, state) => PolicyDetailScreen(
                      policyId: state.pathParameters['id']!,
                    ),
                    routes: [
                      GoRoute(
                        path: 'modifier',
                        builder: (context, state) => PolicyFormScreen(
                          policyId: state.pathParameters['id'],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _sinistresNavigatorKey,
            routes: [
              GoRoute(
                path: '/sinistres',
                builder: (context, state) => const ClaimsListScreen(),
                routes: [
                  GoRoute(
                    path: 'nouveau',
                    builder: (context, state) => ClaimWizardScreen(
                      initialPolicyId: state.uri.queryParameters['policyId'],
                      initialDraftId: state.uri.queryParameters['draftId'],
                    ),
                  ),
                  GoRoute(
                    path: ':id',
                    builder: (context, state) => ClaimDetailScreen(
                      claimId: state.pathParameters['id']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _assistanceNavigatorKey,
            routes: [
              GoRoute(
                path: '/assistance',
                builder: (context, state) => const AssistanceScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _profilNavigatorKey,
            routes: [
              GoRoute(
                path: '/profil',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

// Renders the persistent bottom navigation bar and handles lifecycle sync.
class _MainShellScaffold extends ConsumerStatefulWidget {
  const _MainShellScaffold({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<_MainShellScaffold> createState() => _MainShellScaffoldState();
}

class _MainShellScaffoldState extends ConsumerState<_MainShellScaffold>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshOnResume();
    }
  }

  // Refreshes dashboard and notification providers when returning online.
  Future<void> _refreshOnResume() async {
    final hasNet =
        await ref.read(internetCheckServiceProvider).hasInternetAccess();
    if (!hasNet || !mounted) {
      return;
    }
    ref.invalidate(homeClaimsSummaryProvider);
    ref.invalidate(inAppNotificationsProvider);
    ref.invalidate(homePolicyAlertsProvider);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(claimsRealtimeSyncProvider);

    return Scaffold(
      body: widget.navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: widget.navigationShell.currentIndex,
        onDestinationSelected: (index) {
          widget.navigationShell.goBranch(
            index,
            initialLocation: index == widget.navigationShell.currentIndex,
          );
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Accueil',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_car_outlined),
            selectedIcon: Icon(Icons.directions_car),
            label: 'Contrats',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: 'Sinistres',
          ),
          NavigationDestination(
            icon: Icon(Icons.support_agent_outlined),
            selectedIcon: Icon(Icons.support_agent),
            label: 'Assistance',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
