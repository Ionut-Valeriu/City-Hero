import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/city_hero_logo.dart';
import '../../citizen/models/report_models.dart';
import '../../citizen/services/reports_service.dart';

/// Screen E2 — Înregistrare (Citizen auto-login to E3; Authority returns to E1 pending approval).
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _institutionNameController = TextEditingController();
  final _fiscalCodeController = TextEditingController();

  String _accountType = 'Citizen';
  bool _obscurePassword = true;
  String? _errorMessage;

  List<CoverageZoneItem> _zones = const [];
  List<CategoryItem> _categories = const [];
  final Set<int> _selectedZoneIds = {};
  final Set<int> _selectedCategoryIds = {};
  bool _loadingCoverageOptions = false;
  bool _loadedCoverageOptions = false;

  Future<void> _ensureCoverageOptionsLoaded() async {
    if (_loadedCoverageOptions || _loadingCoverageOptions) return;
    ReportsService? reportsService;
    try {
      reportsService = Provider.of<ReportsService>(context, listen: false);
    } catch (_) {
      return;
    }

    setState(() => _loadingCoverageOptions = true);
    try {
      final results = await Future.wait<dynamic>([
        reportsService.getZones(),
        reportsService.getCategories(),
      ]);
      if (!mounted) return;
      setState(() {
        _zones = results[0] as List<CoverageZoneItem>;
        _categories = results[1] as List<CategoryItem>;
        _loadedCoverageOptions = true;
      });
    } catch (_) {
      // Optional in offline/test contexts; Admin can still configure coverage on approval.
    } finally {
      if (mounted) setState(() => _loadingCoverageOptions = false);
    }
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _institutionNameController.dispose();
    _fiscalCodeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _errorMessage = null);
    if (!_formKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    try {
      final result = await auth.register(
        accountType: _accountType,
        fullName: _fullNameController.text,
        email: _emailController.text,
        password: _passwordController.text,
        institutionName: _accountType == 'Authority'
            ? _institutionNameController.text
            : null,
        fiscalCode:
            _accountType == 'Authority' ? _fiscalCodeController.text : null,
        requestedZoneIds: _accountType == 'Authority' && _selectedZoneIds.isNotEmpty
            ? _selectedZoneIds.toList()
            : null,
        requestedCategoryIds:
            _accountType == 'Authority' && _selectedCategoryIds.isNotEmpty
                ? _selectedCategoryIds.toList()
                : null,
      );

      if (!mounted) return;
      if (result.pendingApproval) {
        const notice =
            'Contul instituțional a fost creat și așteaptă aprobarea Administratorului.';
        context.go('/login', extra: notice);
      }
      // For Citizen, AuthProvider saves the JWT and GoRouter redirects to /citizen (E3).
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage = 'Înregistrarea a eșuat. Încercați din nou.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthProvider>().isLoading;
    final themeProvider = context.watch<ThemeProvider>();
    final theme = Theme.of(context);
    final isAuthority = _accountType == 'Authority';

    return Scaffold(
      body: Stack(
        children: [
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isAuthority ? 540 : 460),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(
                            child: CityHeroLogo(size: 48),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Creează cont CityHero',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 16),
                      SegmentedButton<String>(
                        key: const Key('register_account_type_toggle'),
                        segments: const [
                          ButtonSegment(
                            value: 'Citizen',
                            label: Text('Cetățean'),
                            icon: Icon(Icons.person_outline),
                          ),
                          ButtonSegment(
                            value: 'Authority',
                            label: Text('Autoritate'),
                            icon: Icon(Icons.account_balance_outlined),
                          ),
                        ],
                        selected: {_accountType},
                        onSelectionChanged: isLoading
                            ? null
                            : (selection) {
                                final nextType = selection.first;
                                setState(() {
                                  _accountType = nextType;
                                  _errorMessage = null;
                                });
                                if (nextType == 'Authority') {
                                  _ensureCoverageOptionsLoaded();
                                }
                              },
                      ),
                      const SizedBox(height: 20),
                      if (_errorMessage != null) ...[
                        Container(
                          key: const Key('register_error_banner'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(
                              color: theme.colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      TextFormField(
                        key: const Key('register_fullname_field'),
                        controller: _fullNameController,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Nume complet',
                          prefixIcon: Icon(Icons.badge_outlined),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Numele complet este obligatoriu.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('register_email_field'),
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: Icon(Icons.email_outlined),
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final v = value?.trim() ?? '';
                          if (v.isEmpty || !v.contains('@') || !v.contains('.')) {
                            return 'Introduceți o adresă de email validă.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('register_password_field'),
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        textInputAction: isAuthority
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onFieldSubmitted: (_) {
                          if (!isAuthority) _submit();
                        },
                        decoration: InputDecoration(
                          labelText: 'Parolă (minim 8 caractere)',
                          prefixIcon: const Icon(Icons.lock_outline),
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.length < 8) {
                            return 'Parola trebuie să aibă cel puțin 8 caractere.';
                          }
                          return null;
                        },
                      ),
                      if (isAuthority) ...[
                        const SizedBox(height: 14),
                        TextFormField(
                          key: const Key('register_institution_name_field'),
                          controller: _institutionNameController,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Nume instituție',
                            prefixIcon: Icon(Icons.account_balance_outlined),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Numele instituției este obligatoriu.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          key: const Key('register_cif_field'),
                          controller: _fiscalCodeController,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(),
                          decoration: const InputDecoration(
                            labelText: 'CIF (doar cifre, 2–10 caractere)',
                            prefixIcon: Icon(Icons.numbers_outlined),
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final v = value?.trim() ?? '';
                            if (!RegExp(r'^[0-9]{2,10}$').hasMatch(v)) {
                              return 'CIF-ul trebuie să conțină doar cifre (2–10 caractere).';
                            }
                            return null;
                          },
                        ),
                        if (_loadingCoverageOptions) ...[
                          const SizedBox(height: 14),
                          const LinearProgressIndicator(),
                        ] else if (_zones.isNotEmpty || _categories.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Container(
                            key: const Key('register_coverage_section'),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.5),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Arie geografică și categorii propuse',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Opțional — selecția va fi verificată și confirmată de Administrator la aprobare.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                if (_zones.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    'Zone acoperite (implicit: Tot orașul)',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: _zones.map((z) {
                                      final selected =
                                          _selectedZoneIds.contains(z.id);
                                      return FilterChip(
                                        key: Key('register_zone_chip_${z.code}'),
                                        visualDensity: VisualDensity.compact,
                                        label: Text(z.name),
                                        selected: selected,
                                        onSelected: isLoading
                                            ? null
                                            : (checked) {
                                                setState(() {
                                                  if (checked) {
                                                    if (z.isCityWide) {
                                                      _selectedZoneIds
                                                        ..clear()
                                                        ..add(z.id);
                                                    } else {
                                                      _selectedZoneIds
                                                          .removeWhere(
                                                        (id) => _zones.any(
                                                          (other) =>
                                                              other.id == id &&
                                                              other.isCityWide,
                                                        ),
                                                      );
                                                      _selectedZoneIds.add(z.id);
                                                    }
                                                  } else {
                                                    _selectedZoneIds.remove(z.id);
                                                  }
                                                });
                                              },
                                      );
                                    }).toList(),
                                  ),
                                ],
                                if (_categories.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    'Categorii de competență (implicit: Toate)',
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: _categories.map((c) {
                                      final selected =
                                          _selectedCategoryIds.contains(c.id);
                                      return FilterChip(
                                        key: Key('register_cat_chip_${c.id}'),
                                        visualDensity: VisualDensity.compact,
                                        label: Text(c.name),
                                        selected: selected,
                                        onSelected: isLoading
                                            ? null
                                            : (checked) {
                                                setState(() {
                                                  if (checked) {
                                                    _selectedCategoryIds
                                                        .add(c.id);
                                                  } else {
                                                    _selectedCategoryIds
                                                        .remove(c.id);
                                                  }
                                                });
                                              },
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        key: const Key('register_submit_button'),
                        onPressed: isLoading ? null : _submit,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: isLoading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Text('Creează cont'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: isLoading ? null : () => context.go('/login'),
                        child: const Text('Ai deja cont? Autentifică-te'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
          Positioned(
            top: 12,
            right: 12,
            child: SafeArea(
              child: IconButton(
                key: const Key('auth_theme_toggle_button'),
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
            ),
          ),
        ],
      ),
    );
  }
}
