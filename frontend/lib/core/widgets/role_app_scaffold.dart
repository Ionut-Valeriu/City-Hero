import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_provider.dart';

/// Shared scaffold for all authenticated role pages, providing a responsive
/// header, role indicator (on wide screens), and global Logout ("Deconectare").
class RoleAppScaffold extends StatelessWidget {
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;

  const RoleAppScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.bottomNavigationBar,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    final isCompact = MediaQuery.sizeOf(context).width < 640;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: isCompact ? 12 : null,
        title: Row(
          children: [
            const Icon(Icons.location_city_rounded, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: isCompact
                    ? Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        )
                    : null,
              ),
            ),
            if (!isCompact && user != null) ...[
              const SizedBox(width: 12),
              Chip(
                label: Text(user.role.displayName),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ],
        ),
        actions: [
          ...?actions,
          if (!isCompact && user != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                child: Text(
                  user.fullName,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
          if (isCompact)
            IconButton(
              key: const Key('global_logout_button'),
              tooltip: 'Deconectare',
              onPressed: () => auth.logout(),
              icon: const Icon(Icons.logout_rounded),
            )
          else ...[
            TextButton.icon(
              key: const Key('global_logout_button'),
              onPressed: () => auth.logout(),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Deconectare'),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
      body: body,
      bottomNavigationBar: bottomNavigationBar,
      floatingActionButton: floatingActionButton,
    );
  }
}
