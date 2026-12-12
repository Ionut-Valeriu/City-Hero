import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/city_hero_logo.dart';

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
                constraints: const BoxConstraints(maxWidth: 460),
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
                            : (selection) => setState(() {
                                  _accountType = selection.first;
                                  _errorMessage = null;
                                }),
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
