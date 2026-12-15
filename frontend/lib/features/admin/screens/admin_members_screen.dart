import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/auth/auth_models.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/filter_dropdown.dart';
import '../../../core/widgets/role_app_scaffold.dart';
import '../../citizen/models/report_models.dart';
import '../../citizen/services/reports_service.dart';
import '../services/admin_members_service.dart';

/// Screen E12 — Conturi instituții (Admin approves or rejects Authority requests).
class AdminMembersScreen extends StatefulWidget {
  const AdminMembersScreen({super.key});

  @override
  State<AdminMembersScreen> createState() => _AdminMembersScreenState();
}

class _AdminMembersScreenState extends State<AdminMembersScreen> {
  String _activeTab = 'members';
  String _statusFilter = 'pending';
  List<InstitutionMember> _members = [];
  List<ExternalAuthorityContact> _contacts = [];
  List<CoverageZoneItem> _zones = [];
  List<CategoryItem> _categories = [];
  bool _isLoading = true;
  bool _loadingContacts = false;
  bool _contactsLoaded = false;
  int? _busyUserId;
  int? _busyContactId;
  String? _errorMessage;
  String? _contactsError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadCatalogs();
      _loadMembers();
    });
  }

  Future<void> _loadCatalogs() async {
    try {
      final reportsService = context.read<ReportsService>();
      final results = await Future.wait([
        reportsService.getZones(),
        reportsService.getCategories(),
      ]);
      if (!mounted) return;
      setState(() {
        _zones = results[0] as List<CoverageZoneItem>;
        _categories = results[1] as List<CategoryItem>;
      });
    } catch (_) {
      // Optional catalogs degrade gracefully if unavailable in isolated tests.
    }
  }

  Future<void> _loadMembers() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final service = context.read<AdminMembersService>();
      final items = await service.getMembers(status: _statusFilter);
      if (!mounted) return;
      setState(() => _members = items);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage = 'Nu s-au putut încărca cererile de conturi.',
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _approve(
    InstitutionMember member, {
    List<int>? zoneIds,
    List<int>? categoryIds,
  }) async {
    setState(() => _busyUserId = member.userId);
    try {
      await context.read<AdminMembersService>().approveMember(
            member.userId,
            zoneIds: zoneIds,
            categoryIds: categoryIds,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Contul pentru ${member.fullName} (${member.institutionName}) a fost aprobat.',
          ),
        ),
      );
      await _loadMembers();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _busyUserId = null);
    }
  }

  Future<void> _configureCoverage(
    InstitutionMember member, {
    required bool approveOnSave,
  }) async {
    if (_zones.isEmpty && _categories.isEmpty) {
      await _loadCatalogs();
      if (!mounted) return;
    }

    final selectedZones = Set<int>.from(member.zoneIds);
    final selectedCategories = Set<int>.from(member.categoryIds);

    final decision = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final theme = Theme.of(dialogCtx);
          return AlertDialog(
            key: const Key('admin_coverage_dialog'),
            title: Text(
              'Editează date — ${member.institutionName}',
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Zone geografice acoperite',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Lasă neselectat (sau alege „Tot orașul”) pentru acoperire pe tot municipiul.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _zones.map((z) {
                        final isSelected = selectedZones.contains(z.id);
                        return FilterChip(
                          key: Key('coverage_zone_chip_${z.code}'),
                          label: Text(z.name),
                          selected: isSelected,
                          onSelected: (checked) {
                            setDialogState(() {
                              if (checked) {
                                if (z.isCityWide) {
                                  selectedZones
                                    ..clear()
                                    ..add(z.id);
                                } else {
                                  selectedZones.removeWhere(
                                    (id) => _zones.any(
                                      (other) =>
                                          other.id == id && other.isCityWide,
                                    ),
                                  );
                                  selectedZones.add(z.id);
                                }
                              } else {
                                selectedZones.remove(z.id);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Categorii de competență',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Lasă neselectat pentru toate categoriile de sesizări.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _categories.map((c) {
                        final isSelected = selectedCategories.contains(c.id);
                        return FilterChip(
                          key: Key('coverage_cat_chip_${c.id}'),
                          label: Text(c.name),
                          selected: isSelected,
                          onSelected: (checked) {
                            setDialogState(() {
                              if (checked) {
                                selectedCategories.add(c.id);
                              } else {
                                selectedCategories.remove(c.id);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(null),
                child: const Text('Anulează'),
              ),
              if (approveOnSave) ...[
                OutlinedButton(
                  key: const Key('admin_save_pending_coverage_button'),
                  onPressed: () => Navigator.of(ctx).pop('save'),
                  child: const Text('Salvează'),
                ),
                FilledButton(
                  key: const Key('admin_save_coverage_button'),
                  onPressed: () => Navigator.of(ctx).pop('approve'),
                  child: const Text('Salvează și aprobă'),
                ),
              ] else
                FilledButton(
                  key: const Key('admin_save_coverage_button'),
                  onPressed: () => Navigator.of(ctx).pop('save'),
                  child: const Text('Salvează'),
                ),
            ],
          );
        },
      ),
    );

    if (decision == null || !mounted) return;

    if (decision == 'approve') {
      await _approve(
        member,
        zoneIds: selectedZones.toList(),
        categoryIds: selectedCategories.toList(),
      );
      return;
    }

    setState(() => _busyUserId = member.userId);
    try {
      await context.read<AdminMembersService>().updateMemberCoverage(
            member.userId,
            zoneIds: selectedZones.toList(),
            categoryIds: selectedCategories.toList(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Aria de acoperire pentru ${member.institutionName} a fost actualizată.',
          ),
        ),
      );
      await _loadMembers();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _busyUserId = null);
    }
  }

  Future<void> _reject(InstitutionMember member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Respinge cererea'),
        content: Text(
          'Sigur doriți să respingeți cererea contului ${member.fullName} (${member.institutionName})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Anulează'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Respinge'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busyUserId = member.userId);
    try {
      await context.read<AdminMembersService>().rejectMember(member.userId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cererea pentru ${member.fullName} a fost respinsă.'),
        ),
      );
      await _loadMembers();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _busyUserId = null);
    }
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}.${two(local.month)}.${local.year} ${two(local.hour)}:${two(local.minute)}';
  }

  Future<void> _loadContacts() async {
    setState(() {
      _loadingContacts = true;
      _contactsError = null;
    });
    try {
      final items =
          await context.read<AdminMembersService>().getExternalContacts();
      if (!mounted) return;
      setState(() {
        _contacts = items;
        _contactsLoaded = true;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _contactsError = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _contactsError = 'Nu s-au putut încărca contactele de email.',
      );
    } finally {
      if (mounted) setState(() => _loadingContacts = false);
    }
  }

  Future<void> _openContactDialog({ExternalAuthorityContact? existing}) async {
    if (_zones.isEmpty && _categories.isEmpty) {
      await _loadCatalogs();
      if (!mounted) return;
    }

    if (_zones.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nu s-au putut încărca zonele geografice.'),
        ),
      );
      return;
    }

    final formKey = GlobalKey<FormState>();
    int? selectedZoneId = existing?.zoneId ?? _zones.first.id;
    int? selectedCategoryId = existing?.categoryId;
    final institutionController =
        TextEditingController(text: existing?.institutionName ?? '');
    final emailController =
        TextEditingController(text: existing?.email ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          return AlertDialog(
            key: const Key('admin_external_contact_dialog'),
            title: Text(
              existing == null
                  ? 'Adaugă contact email fallback'
                  : 'Editează contact email',
            ),
            content: SizedBox(
              width: 440,
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FormSelectDropdown<int>(
                        fieldKey: const Key('contact_zone_dropdown'),
                        value: selectedZoneId,
                        placeholder: 'Selectează zona',
                        prefixIcon: Icons.map_outlined,
                        items: _zones
                            .map(
                              (z) => DropdownMenuItem<int>(
                                value: z.id,
                                child: Text(z.name),
                              ),
                            )
                            .toList(),
                        onChanged: (v) =>
                            setDialogState(() => selectedZoneId = v),
                      ),
                      const SizedBox(height: 12),
                      FormSelectDropdown<int?>(
                        fieldKey: const Key('contact_category_dropdown'),
                        value: selectedCategoryId,
                        placeholder: 'Toate categoriile (general pe zonă)',
                        prefixIcon: Icons.category_outlined,
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('Toate categoriile (general pe zonă)'),
                          ),
                          ..._categories.map(
                            (c) => DropdownMenuItem<int?>(
                              value: c.id,
                              child: Text(c.name),
                            ),
                          ),
                        ],
                        onChanged: (v) =>
                            setDialogState(() => selectedCategoryId = v),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('contact_institution_field'),
                        controller: institutionController,
                        decoration: const InputDecoration(
                          labelText: 'Nume instituție',
                          prefixIcon: Icon(Icons.account_balance_outlined),
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) {
                            return 'Numele instituției este obligatoriu.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('contact_email_field'),
                        controller: emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email oficial sesizări',
                          prefixIcon: Icon(Icons.email_outlined),
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          final trimmed = v?.trim() ?? '';
                          if (trimmed.isEmpty ||
                              !trimmed.contains('@') ||
                              !trimmed.contains('.')) {
                            return 'Introduceți o adresă de email validă.';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Anulează'),
              ),
              FilledButton(
                key: const Key('contact_save_button'),
                onPressed: () {
                  if (formKey.currentState!.validate() &&
                      selectedZoneId != null) {
                    Navigator.of(ctx).pop(true);
                  }
                },
                child: const Text('Salvează'),
              ),
            ],
          );
        },
      ),
    );

    final instName = institutionController.text;
    final email = emailController.text;
    institutionController.dispose();
    emailController.dispose();

    if (saved != true || selectedZoneId == null || !mounted) return;

    setState(() => _busyContactId = existing?.id ?? -1);
    try {
      final service = context.read<AdminMembersService>();
      if (existing == null) {
        await service.createExternalContact(
          zoneId: selectedZoneId!,
          categoryId: selectedCategoryId,
          institutionName: instName,
          email: email,
        );
      } else {
        await service.updateExternalContact(
          existing.id,
          zoneId: selectedZoneId!,
          categoryId: selectedCategoryId,
          institutionName: instName,
          email: email,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            existing == null
                ? 'Contactul de email a fost adăugat.'
                : 'Contactul de email a fost actualizat.',
          ),
        ),
      );
      await _loadContacts();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _busyContactId = null);
    }
  }

  Future<void> _deleteContact(ExternalAuthorityContact contact) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Șterge contact email'),
        content: Text(
          'Sigur doriți să ștergeți contactul ${contact.institutionName} (${contact.email}) pentru ${contact.zoneName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Anulează'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Șterge'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busyContactId = contact.id);
    try {
      await context.read<AdminMembersService>().deleteExternalContact(contact.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Contactul ${contact.institutionName} a fost șters.'),
        ),
      );
      await _loadContacts();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _busyContactId = null);
    }
  }

  Widget _buildContactsTab(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Text(
                'Adresele oficiale folosite automat pentru trimiterea sesizărilor pe email când nicio autoritate aprobată din platformă nu acoperă zona și categoria respectivă.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            FilledButton.icon(
              key: const Key('admin_add_contact_button'),
              onPressed: _busyContactId != null
                  ? null
                  : () => _openContactDialog(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Adaugă contact'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: _loadingContacts
              ? const Center(child: CircularProgressIndicator())
              : _contactsError != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _contactsError!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _loadContacts,
                            child: const Text('Reîncearcă'),
                          ),
                        ],
                      ),
                    )
                  : _contacts.isEmpty
                      ? const Center(
                          child: Text(
                            'Nu există contacte de email fallback configurate.',
                          ),
                        )
                      : Card(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SingleChildScrollView(
                              child: DataTable(
                                columnSpacing: 20,
                                horizontalMargin: 16,
                                columns: const [
                                  DataColumn(label: Text('Zonă')),
                                  DataColumn(label: Text('Categorie')),
                                  DataColumn(label: Text('Instituție')),
                                  DataColumn(label: Text('Email')),
                                  DataColumn(label: Text('Acțiuni')),
                                ],
                                rows: _contacts.map((c) {
                                  final busy = _busyContactId == c.id;
                                  return DataRow(
                                    cells: [
                                      DataCell(Text(c.zoneName)),
                                      DataCell(
                                        Text(
                                          c.categoryName ?? 'Toate categoriile',
                                        ),
                                      ),
                                      DataCell(Text(c.institutionName)),
                                      DataCell(
                                        SelectableText(
                                          c.email,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      DataCell(
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            OutlinedButton.icon(
                                              key: Key('edit_contact_${c.id}'),
                                              onPressed: busy
                                                  ? null
                                                  : () => _openContactDialog(
                                                        existing: c,
                                                      ),
                                              icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 16,
                                              ),
                                              label: const Text('Editează'),
                                            ),
                                            const SizedBox(width: 6),
                                            IconButton.outlined(
                                              key: Key('delete_contact_${c.id}'),
                                              tooltip: 'Șterge contact',
                                              onPressed: busy
                                                  ? null
                                                  : () => _deleteContact(c),
                                              icon: Icon(
                                                Icons.delete_outline_rounded,
                                                size: 18,
                                                color: theme.colorScheme.error,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                        ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return RoleAppScaffold(
      title: 'Conturi instituții (E12)',
      compactTitle: 'Admin',
      actions: [
        IconButton(
          tooltip: 'Reîncarcă',
          onPressed: _activeTab == 'members'
              ? (_isLoading ? null : _loadMembers)
              : (_loadingContacts ? null : _loadContacts),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<String>(
                  key: const Key('admin_section_tabs'),
                  segments: const [
                    ButtonSegment(
                      value: 'members',
                      label: Text('Conturi instituții'),
                      icon: Icon(Icons.account_balance_outlined, size: 18),
                    ),
                    ButtonSegment(
                      value: 'contacts',
                      label: Text('Contacte email fallback'),
                      icon: Icon(Icons.forward_to_inbox_outlined, size: 18),
                    ),
                  ],
                  selected: {_activeTab},
                  onSelectionChanged: (sel) {
                    final next = sel.first;
                    setState(() => _activeTab = next);
                    if (next == 'contacts' && !_contactsLoaded) {
                      _loadContacts();
                    }
                  },
                ),
                if (_activeTab == 'members') ...[
                  ChoiceChip(
                    label: const Text('În așteptare'),
                    selected: _statusFilter == 'pending',
                    onSelected: (_) {
                      setState(() => _statusFilter = 'pending');
                      _loadMembers();
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Aprobate'),
                    selected: _statusFilter == 'approved',
                    onSelected: (_) {
                      setState(() => _statusFilter = 'approved');
                      _loadMembers();
                    },
                  ),
                  ChoiceChip(
                    label: const Text('Toate'),
                    selected: _statusFilter == 'all',
                    onSelected: (_) {
                      setState(() => _statusFilter = 'all');
                      _loadMembers();
                    },
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _activeTab == 'contacts'
                  ? _buildContactsTab(theme)
                  : _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _errorMessage != null
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _errorMessage!,
                                style: TextStyle(color: theme.colorScheme.error),
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                onPressed: _loadMembers,
                                child: const Text('Reîncearcă'),
                              ),
                            ],
                          ),
                        )
                      : _members.isEmpty
                          ? const Center(
                              child: Text(
                                'Nu există cereri de conturi instituționale pentru filtrul selectat.',
                              ),
                            )
                          : Card(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: SingleChildScrollView(
                                  child: DataTable(
                                    columnSpacing: 20,
                                    horizontalMargin: 16,
                                    columns: const [
                                      DataColumn(label: Text('Reprezentant')),
                                      DataColumn(label: Text('Email')),
                                      DataColumn(label: Text('Instituție')),
                                      DataColumn(label: Text('CIF')),
                                      DataColumn(label: Text('Arie & Categorii')),
                                      DataColumn(label: Text('Data cererii')),
                                      DataColumn(label: Text('Stare')),
                                      DataColumn(label: Text('Acțiuni')),
                                    ],
                                    rows: _members.map((member) {
                                      final busy = _busyUserId == member.userId;
                                      return DataRow(
                                        cells: [
                                          DataCell(Text(member.fullName)),
                                          DataCell(Text(member.email)),
                                          DataCell(Text(member.institutionName)),
                                          DataCell(Text(member.fiscalCode)),
                                          DataCell(
                                            ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxWidth: 230,
                                              ),
                                              child: Text(
                                                member.coverageSummary,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style:
                                                    theme.textTheme.bodySmall,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(_formatDate(member.createdAt)),
                                          ),
                                          DataCell(
                                            Chip(
                                              label: Text(
                                                member.isApproved
                                                    ? 'Aprobat'
                                                    : 'În așteptare',
                                              ),
                                              backgroundColor: (member.isApproved
                                                      ? Colors.green
                                                      : Colors.amber.shade800)
                                                  .withValues(alpha: 0.16),
                                              labelStyle: TextStyle(
                                                color: member.isApproved
                                                    ? Colors.green.shade600
                                                    : Colors.amber.shade800,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            member.isApproved
                                                ? OutlinedButton.icon(
                                                    key: Key(
                                                      'edit_coverage_${member.userId}',
                                                    ),
                                                    onPressed: busy
                                                        ? null
                                                        : () =>
                                                            _configureCoverage(
                                                              member,
                                                              approveOnSave:
                                                                  false,
                                                            ),
                                                    icon: const Icon(
                                                      Icons.tune_rounded,
                                                      size: 16,
                                                    ),
                                                    label: const Text(
                                                      'Editează date',
                                                    ),
                                                  )
                                                : Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      FilledButton(
                                                        key: Key(
                                                          'approve_member_${member.userId}',
                                                        ),
                                                        onPressed: busy
                                                            ? null
                                                            : () =>
                                                                _approve(member),
                                                        child: const Text(
                                                          'Aprobă',
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      OutlinedButton.icon(
                                                        key: Key(
                                                          'approve_with_coverage_${member.userId}',
                                                        ),
                                                        onPressed: busy
                                                            ? null
                                                            : () =>
                                                                _configureCoverage(
                                                                  member,
                                                                  approveOnSave:
                                                                      true,
                                                                ),
                                                        icon: const Icon(
                                                          Icons.tune_rounded,
                                                          size: 16,
                                                        ),
                                                        label: const Text(
                                                          'Editează date',
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      OutlinedButton(
                                                        key: Key(
                                                          'reject_member_${member.userId}',
                                                        ),
                                                        onPressed: busy
                                                            ? null
                                                            : () =>
                                                                _reject(member),
                                                        child: const Text(
                                                          'Respinge',
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                          ),
                                        ],
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
