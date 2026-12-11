import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_client.dart';
import '../../citizen/models/report_models.dart';
import '../../citizen/services/reports_service.dart';
import '../../citizen/widgets/report_preview_sheet.dart';

/// Screen E11 — Modal actualizare stare sesizare (tranziții legale + notă obligatorie pentru cetățeni).
Future<UpdateReportStatusResult?> showUpdateStatusModal(
  BuildContext context, {
  required ReportDetails report,
}) {
  if (report.allowedNextStatuses.isEmpty) {
    return Future<UpdateReportStatusResult?>.value(null);
  }
  return showDialog<UpdateReportStatusResult>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _UpdateStatusDialog(report: report),
  );
}

class _UpdateStatusDialog extends StatefulWidget {
  final ReportDetails report;

  const _UpdateStatusDialog({required this.report});

  @override
  State<_UpdateStatusDialog> createState() => _UpdateStatusDialogState();
}

class _UpdateStatusDialogState extends State<_UpdateStatusDialog> {
  final _formKey = GlobalKey<FormState>();
  final _noteController = TextEditingController();
  late String _selectedStatus;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.report.allowedNextStatuses.first;
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      final result = await context.read<ReportsService>().updateReportStatus(
            reportId: widget.report.id,
            newStatus: _selectedStatus,
            note: _noteController.text.trim(),
          );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage =
            'Nu s-a putut actualiza starea sesizării. Încearcă din nou.',
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allowed = widget.report.allowedNextStatuses;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final dialogWidth = (screenWidth - 64).clamp(280.0, 480.0);

    return AlertDialog(
      key: const Key('update_status_dialog'),
      title: Text('Actualizare stare #${widget.report.id} (E11)'),
      content: SizedBox(
        width: dialogWidth,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Stare curentă:',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Chip(
                      label: Text(widget.report.statusLabelRo),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: statusColor(widget.report.status)
                          .withValues(alpha: 0.15),
                      labelStyle: TextStyle(
                        color: statusColor(widget.report.status),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  key: const Key('status_transition_dropdown'),
                  initialValue: _selectedStatus,
                  decoration: const InputDecoration(
                    labelText: 'Stare nouă *',
                    border: OutlineInputBorder(),
                  ),
                  items: allowed
                      .map(
                        (s) => DropdownMenuItem<String>(
                          value: s,
                          child: Text(reportStatusLabelRo(s)),
                        ),
                      )
                      .toList(),
                  onChanged: _submitting
                      ? null
                      : (v) {
                          if (v != null) {
                            setState(() => _selectedStatus = v);
                          }
                        },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  key: const Key('status_note_field'),
                  controller: _noteController,
                  enabled: !_submitting,
                  maxLines: 4,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Notă explicativă pentru cetățeni *',
                    hintText:
                        'Ex: Echipa de intervenție a fost trimisă pe teren / lucrarea a fost finalizată.',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (trimmed.isEmpty) {
                      return 'Nota explicativă pentru cetățeni este obligatorie.';
                    }
                    if (trimmed.length > 500) {
                      return 'Nota poate avea maxim 500 de caractere.';
                    }
                    return null;
                  },
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _errorMessage!,
                    key: const Key('status_modal_error'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('status_cancel_button'),
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Anulează'),
        ),
        FilledButton.icon(
          key: const Key('status_submit_button'),
          onPressed: _submitting ? null : _submit,
          icon: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_rounded),
          label: const Text('Salvează starea'),
        ),
      ],
    );
  }
}
