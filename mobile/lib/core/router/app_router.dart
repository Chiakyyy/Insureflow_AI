import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/register_screen.dart';
import '../../features/auth/staff_blocked_screen.dart';
import '../../features/assistance/screens/assistance_screen.dart';
import '../../features/claims/claim_detail_screen.dart';
import '../../features/claims/claims_list_screen.dart';
import '../../features/claims/wizard/claim_wizard_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/notifications/notification_center_screen.dart';
import '../../features/policies/contracts_list_screen.dart';
import '../../features/policies/policy_detail_screen.dart';
import '../../features/policies/policy_form_screen.dart';
import '../../features/profile/profile_screen.dart';

// Provides the application router with auth guards and five-tab navigation.
final appRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authControllerProvider);

  return GoRouter(
    initialLocation: '/accueil',
    redirect: (context, state) {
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
        builder: (context, state) => const NotificationCenterScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _MainShellScaffold(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/accueil',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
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
            routes: [
              GoRoute(
                path: '/assistance',
                builder: (context, state) => const AssistanceScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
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

// Renders the persistent bottom navigation bar around the active tab branch.
class _MainShellScaffold extends StatelessWidget {
  const _MainShellScaffold({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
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
