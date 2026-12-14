import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

// Verifies that navigating from notifications to a shell branch throws no key errors.
void main() {
  testWidgets('Navigates from /notifications to /sinistres/:id cleanly',
      (WidgetTester tester) async {
    final rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');
    final branchKey = GlobalKey<NavigatorState>(debugLabel: 'sinistres');

    final router = GoRouter(
      navigatorKey: rootKey,
      initialLocation: '/notifications',
      routes: [
        GoRoute(
          path: '/notifications',
          parentNavigatorKey: rootKey,
          builder: (context, state) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => context.go('/sinistres/claim-123'),
                child: const Text('Open Claim'),
              ),
            ),
          ),
        ),
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => Scaffold(body: shell),
          branches: [
            StatefulShellBranch(
              navigatorKey: branchKey,
              routes: [
                GoRoute(
                  path: '/sinistres',
                  builder: (context, state) => const Text('Claims'),
                  routes: [
                    GoRoute(
                      path: ':id',
                      builder: (context, state) =>
                          Text('Claim ${state.pathParameters['id']}'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Open Claim'));
    await tester.pumpAndSettle();

    expect(find.text('Claim claim-123'), findsOneWidget);
  });

  testWidgets('Switches across all 5 shell tabs without GlobalKey collisions',
      (WidgetTester tester) async {
    final rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');
    final keys = List.generate(
      5,
      (i) => GlobalKey<NavigatorState>(debugLabel: 'branch_$i'),
    );

    final router = GoRouter(
      navigatorKey: rootKey,
      initialLocation: '/accueil',
      routes: [
        GoRoute(
          path: '/notifications',
          parentNavigatorKey: rootKey,
          builder: (context, state) => Scaffold(
            body: TextButton(
              onPressed: () => context.go('/sinistres/claim-1'),
              child: const Text('GoClaim'),
            ),
          ),
        ),
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => Scaffold(
            body: shell,
            bottomNavigationBar: NavigationBar(
              selectedIndex: shell.currentIndex,
              onDestinationSelected: (i) => shell.goBranch(i),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.home), label: 'Accueil'),
                NavigationDestination(icon: Icon(Icons.car_crash), label: 'Contrats'),
                NavigationDestination(icon: Icon(Icons.assignment), label: 'Sinistres'),
                NavigationDestination(icon: Icon(Icons.support), label: 'Assistance'),
                NavigationDestination(icon: Icon(Icons.person), label: 'Profil'),
              ],
            ),
          ),
          branches: [
            StatefulShellBranch(
              navigatorKey: keys[0],
              routes: [
                GoRoute(
                  path: '/accueil',
                  builder: (context, state) => TextButton(
                    onPressed: () => context.push('/notifications'),
                    child: const Text('Bell'),
                  ),
                ),
              ],
            ),
            StatefulShellBranch(
              navigatorKey: keys[1],
              routes: [
                GoRoute(
                  path: '/contrats',
                  builder: (context, state) => const Text('ContratsTab'),
                ),
              ],
            ),
            StatefulShellBranch(
              navigatorKey: keys[2],
              routes: [
                GoRoute(
                  path: '/sinistres',
                  builder: (context, state) => const Text('SinistresTab'),
                  routes: [
                    GoRoute(
                      path: ':id',
                      builder: (context, state) =>
                          Text('Detail ${state.pathParameters['id']}'),
                    ),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              navigatorKey: keys[3],
              routes: [
                GoRoute(
                  path: '/assistance',
                  builder: (context, state) => const Text('AssistanceTab'),
                ),
              ],
            ),
            StatefulShellBranch(
              navigatorKey: keys[4],
              routes: [
                GoRoute(
                  path: '/profil',
                  builder: (context, state) => const Text('ProfilTab'),
                ),
              ],
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Bell'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GoClaim'));
    await tester.pumpAndSettle();
    expect(find.text('Detail claim-1'), findsOneWidget);

    await tester.tap(find.text('Accueil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Contrats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assistance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('ProfilTab'), findsOneWidget);
  });
}