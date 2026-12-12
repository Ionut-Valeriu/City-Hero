import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/auth/auth_models.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/role_app_scaffold.dart';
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
  bool _isLoading = true;
  int? _busyUserId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMembers());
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

  Future<void> _approve(InstitutionMember member) async {
    setState(() => _busyUserId = member.userId);
    try {
      await context.read<AdminMembersService>().approveMember(member.userId);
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
                                                ? const Text('—')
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
                                                      const SizedBox(width: 8),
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
