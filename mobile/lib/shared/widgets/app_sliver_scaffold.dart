import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

// Provides a sliver-based scaffold with optional pull-to-refresh.
class AppSliverScaffold extends StatelessWidget {
  const AppSliverScaffold({
    super.key,
    required this.title,
    required this.slivers,
    this.actions,
    this.onRefresh,
    this.bottomBar,
    this.floatingActionButton,
  });

  final String title;
  final List<Widget> slivers;
  final List<Widget>? actions;
  final Future<void> Function()? onRefresh;
  final Widget? bottomBar;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    final spacing = context.appSpacing;

    final scrollView = CustomScrollView(
      slivers: [
        SliverAppBar.medium(
          title: Text(title),
          actions: actions,
          pinned: true,
        ),
        ...slivers,
        SliverToBoxAdapter(child: SizedBox(height: spacing.xxxl)),
      ],
    );

    return Scaffold(
      body: onRefresh != null
          ? RefreshIndicator(onRefresh: onRefresh!, child: scrollView)
          : scrollView,
      bottomNavigationBar: bottomBar,
      floatingActionButton: floatingActionButton,
    );
  }
}
