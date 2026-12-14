import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/auth/auth_models.dart';
import '../../../core/network/api_client.dart';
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
  String _statusFilter = 'pending';
  List<InstitutionMember> _members = [];
  List<CoverageZoneItem> _zones = [];
  List<CategoryItem> _categories = [];
  bool _isLoading = true;
  int? _busyUserId;
  String? _errorMessage;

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return RoleAppScaffold(
      title: 'Conturi instituții (E12)',
      compactTitle: 'Admin',
      actions: [
        IconButton(
          tooltip: 'Reîncarcă',
          onPressed: _isLoading ? null : _loadMembers,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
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
            ),
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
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
