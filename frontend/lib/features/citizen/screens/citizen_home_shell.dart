import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/role_app_scaffold.dart';

/// Sprint 1 Citizen Home Shell (placeholder for E3 Hartă, E4 Listă, E8 Profil in Sprint 2).
class CitizenHomeShell extends StatefulWidget {
  const CitizenHomeShell({super.key});

  @override
  State<CitizenHomeShell> createState() => _CitizenHomeShellState();
}

class _CitizenHomeShellState extends State<CitizenHomeShell> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titles = ['Hartă (E3)', 'Listă sesizări (E4)', 'Profil (E8)'];
    final descriptions = [
      'Harta interactivă cu sesizările din oraș și indicatorul City Health vor fi disponibile în Sprint 2.',
      'Lista de sesizări cu căutare și filtre va fi disponibilă în Sprint 2.',
      'Profilul cetățeanului cu XP, Nivel, Trust Score și Sesizările mele va fi disponibil în Sprint 2.',
    ];
    final icons = [
      Icons.map_outlined,
      Icons.list_alt_outlined,
      Icons.person_outline,
    ];

    return RoleAppScaffold(
      title: 'CityHero — ${titles[_selectedTab]}',
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icons[_selectedTab],
                      size: 56,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      titles[_selectedTab],
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      descriptions[_selectedTab],
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) => setState(() => _selectedTab = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.map_outlined), label: 'Hartă'),
          NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            label: 'Sesizări',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
