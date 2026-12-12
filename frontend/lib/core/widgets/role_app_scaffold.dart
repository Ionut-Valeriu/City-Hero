import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/auth_provider.dart';
import '../theme/theme_provider.dart';
import 'city_hero_logo.dart';

/// Shared scaffold for all authenticated role pages, providing a clickable
/// CityHero logo (back to role home), Light/Dark toggle, clickable account pill,
/// and global Logout ("Deconectare").
class RoleAppScaffold extends StatelessWidget {
  final String title;
  final String? compactTitle;
  final Widget body;
  final List<Widget>? actions;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final VoidCallback? onLogoTap;

  const RoleAppScaffold({
    super.key,
    required this.title,
    this.compactTitle,
    required this.body,
    this.actions,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.onLogoTap,
  });

  void _handleLogoTap(BuildContext context, AuthProvider auth) {
    if (onLogoTap != null) {
      onLogoTap!();
      return;
    }
    final user = auth.user;
    if (user != null) {
      context.go(user.role.homeRoute);
    }
  }

  void _handleAccountTap(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    if (location != '/account') {
      context.push('/account');
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final themeProvider = context.watch<ThemeProvider>();
    final user = auth.user;
    final theme = Theme.of(context);
    final isCompact = MediaQuery.sizeOf(context).width < 680;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: isCompact ? 12 : 16,
        title: Row(
          children: [
            Flexible(
              child: InkWell(
                key: const Key('app_logo_home_button'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => _handleLogoTap(context, auth),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CityHeroLogo(size: 28),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          isCompact ? (compactTitle ?? 'CityHero') : title,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!isCompact && user != null) ...[
              const SizedBox(width: 8),
              Chip(
                label: Text(user.role.displayName),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ],
        ),
        actions: [
          ...?actions,
          IconButton(
            key: const Key('theme_toggle_button'),
            tooltip: themeProvider.isDark
                ? 'Comută pe tema luminoasă'
                : 'Comută pe tema întunecată',
            onPressed: themeProvider.toggle,
            icon: Icon(
              themeProvider.isDark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
          ),
          if (user != null) ...[
            if (isCompact)
              IconButton(
                key: const Key('app_user_account_button'),
                tooltip: 'Setări cont (${user.fullName})',
                onPressed: () => _handleAccountTap(context),
                icon: const Icon(Icons.manage_accounts_outlined),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: InkWell(
                  key: const Key('app_user_account_button'),
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _handleAccountTap(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 13,
                          backgroundColor: theme.colorScheme.primaryContainer,
                          child: Text(
                            user.fullName.isNotEmpty
                                ? user.fullName[0].toUpperCase()
                                : 'U',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: Text(
                            user.fullName,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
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
              icon: const Icon(Icons.logout_rounded, size: 18),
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
