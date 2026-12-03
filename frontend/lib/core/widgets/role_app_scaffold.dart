import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_provider.dart';

/// Shared scaffold for all authenticated role pages, providing a consistent
/// header, role indicator, and global Logout action ("Deconectare").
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

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.location_city_rounded),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (user != null) ...[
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
          if (user != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                child: Text(
                  user.fullName,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
          TextButton.icon(
            key: const Key('global_logout_button'),
            onPressed: () => auth.logout(),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Deconectare'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: body,
      bottomNavigationBar: bottomNavigationBar,
      floatingActionButton: floatingActionButton,
    );
  }
}
