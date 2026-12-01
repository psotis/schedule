import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:scheldule/models/appointment_model.dart';
import 'package:scheldule/repositories/appointment_repository.dart';

double _totalPaid(List<AppointMent> appointments) =>
    appointments.fold<int>(
      0,
      (total, appointment) => total + (appointment.paidAmount * 100).round(),
    ) /
    100;

class CustomerPaymentHistorySummary extends StatefulWidget {
  const CustomerPaymentHistorySummary({
    super.key,
    required this.customer,
    required this.repository,
  });
  final AppointMent customer;
  final AppointmentRepository repository;

  @override
  State<CustomerPaymentHistorySummary> createState() =>
      _CustomerPaymentHistorySummaryState();
}

class _CustomerPaymentHistorySummaryState
    extends State<CustomerPaymentHistorySummary> {
  bool _opening = false;

  Future<void> _open() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => CustomerPaymentHistoryDialog(
          customer: widget.customer,
          repository: widget.repository,
        ),
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: _PaymentHistoryData(
      key: ValueKey('customer-payment-summary-${widget.customer.id}'),
      customerId: widget.customer.id,
      repository: widget.repository,
      builder: (context, appointments, loading, error, retry) => Column(
        children: [
          if (loading && appointments.isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Φόρτωση ιστορικού…'),
            ),
          if (!error && (!loading || appointments.isNotEmpty))
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 18,
              runSpacing: 8,
              children: [
                Text('Συνολικά ραντεβού: ${appointments.length}'),
                Text(
                  'Συνολική πληρωμή: ${_totalPaid(appointments).toStringAsFixed(2)} €',
                ),
              ],
            ),
          if (error)
            TextButton.icon(
              onPressed: retry,
              icon: const Icon(Icons.refresh),
              label: const Text('Δεν φορτώθηκε το ιστορικό — δοκίμασε ξανά'),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _opening ? null : _open,
            icon: const Icon(Icons.receipt_long_outlined),
            label: const Text('Πληρωμές ανά ραντεβού'),
          ),
        ],
      ),
    ),
  );
}

class CustomerPaymentHistoryDialog extends StatelessWidget {
  const CustomerPaymentHistoryDialog({
    super.key,
    required this.customer,
    required this.repository,
  });
  final AppointMent customer;
  final AppointmentRepository repository;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      backgroundColor: theme.colorScheme.surface,
      alignment: Alignment.centerRight,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 540,
        height: MediaQuery.sizeOf(context).height * .9,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 8, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Πληρωμές ανά ραντεβού',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${customer.name} ${customer.surname}',
                          style: theme.textTheme.bodyMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Κλείσιμο',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _PaymentHistoryData(
                customerId: customer.id,
                repository: repository,
                closeOnSessionChange: true,
                builder: (context, appointments, loading, error, retry) {
                  if (error) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.error_outline,
                              color: theme.colorScheme.error,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Δεν ήταν δυνατή η φόρτωση του ιστορικού πληρωμών.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: retry,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Δοκίμασε ξανά'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  if (loading && appointments.isEmpty) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final sorted = [...appointments]
                    ..sort((a, b) {
                      final first = a.date?.toDate(), second = b.date?.toDate();
                      if (first == null) {
                        return second == null ? a.id.compareTo(b.id) : 1;
                      }
                      if (second == null) return -1;
                      final order = second.compareTo(first);
                      return order == 0 ? a.id.compareTo(b.id) : order;
                    });
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (loading) const LinearProgressIndicator(),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 16,
                            runSpacing: 8,
                            children: [
                              Text(
                                '${sorted.length} ραντεβού',
                                style: TextStyle(
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                              ),
                              Text(
                                '${_totalPaid(sorted).toStringAsFixed(2)} €',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (sorted.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                          child: Text(
                            'Πιο πρόσφατα πρώτα · Εισπράξεις ανά ραντεβού',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      Expanded(
                        child: sorted.isEmpty
                            ? const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.event_busy_outlined, size: 36),
                                      SizedBox(height: 12),
                                      Text(
                                        'Δεν υπάρχουν ραντεβού για αυτόν τον πελάτη.',
                                        textAlign: TextAlign.center,
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  16,
                                ),
                                itemCount: sorted.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, index) =>
                                    _AppointmentPaymentRow(
                                      appointment: sorted[index],
                                    ),
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppointmentPaymentRow extends StatelessWidget {
  const _AppointmentPaymentRow({required this.appointment});
  final AppointMent appointment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final start = appointment.date?.toDate();
    final end = appointment.endDate?.toDate();
    var date = start == null
        ? 'Χωρίς ημερομηνία'
        : DateFormat('dd/MM/yyyy · HH:mm').format(start);
    if (start != null && end != null) {
      final sameDay =
          start.year == end.year &&
          start.month == end.month &&
          start.day == end.day;
      date +=
          ' – ${DateFormat(sameDay ? 'HH:mm' : 'dd/MM/yyyy HH:mm').format(end)}';
    }
    final detail = [
      if ((appointment.employee ?? '').trim().isNotEmpty)
        appointment.employee!.trim(),
      if ((appointment.position ?? '').trim().isNotEmpty)
        appointment.position!.trim(),
    ].join(' · ');
    return Card(
      key: ValueKey('customer-appointment-payment-${appointment.id}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 14,
              runSpacing: 10,
              children: [
                Text(
                  date,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${appointment.paidAmount.toStringAsFixed(2)} €',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: appointment.paidAmount > 0
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (detail.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(detail, style: theme.textTheme.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}

typedef _HistoryBuilder = Widget Function(
  BuildContext,
  List<AppointMent>,
  bool,
  bool,
  VoidCallback,
);

class _PaymentHistoryData extends StatefulWidget {
  const _PaymentHistoryData({
    super.key,
    required this.customerId,
    required this.repository,
    required this.builder,
    this.closeOnSessionChange = false,
  });
  final String customerId;
  final AppointmentRepository repository;
  final _HistoryBuilder builder;
  final bool closeOnSessionChange;

  @override
  State<_PaymentHistoryData> createState() => _PaymentHistoryDataState();
}

class _PaymentHistoryDataState extends State<_PaymentHistoryData> {
  List<AppointMent> _appointments = [];
  bool _loading = true, _error = false;
  int _request = 0;
  StreamSubscription<void>? _changes;
  StreamSubscription<int>? _sessions;

  @override
  void initState() {
    super.initState();
    _subscribe();
    _load();
  }

  void _subscribe() {
    _changes = widget.repository.changes.listen((_) => _load());
    _sessions = widget.repository.apiClient.sessionChanges.listen((_) {
      if (!mounted) return;
      _request++;
      setState(() {
        _appointments = [];
        _loading = true;
        _error = false;
      });
      if (widget.closeOnSessionChange &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      } else {
        _load();
      }
    });
  }

  @override
  void didUpdateWidget(_PaymentHistoryData oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.customerId != widget.customerId ||
        oldWidget.repository != widget.repository) {
      _changes?.cancel();
      _sessions?.cancel();
      _appointments = [];
      _loading = true;
      _error = false;
      _subscribe();
      _load();
    }
  }

  Future<void> _load() async {
    if (!mounted) return;    final request = ++_request;
    final revision = widget.repository.apiClient.sessionRevision;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final appointments = await widget.repository.fetchAppointmentsForClient(
        widget.customerId,
      );
      if (!mounted ||
          request != _request ||
          revision != widget.repository.apiClient.sessionRevision) {
        return;
      }
      setState(() {
        _appointments = appointments;
        _loading = false;
      });
    } catch (_) {
      if (!mounted ||
          request != _request ||
          revision != widget.repository.apiClient.sessionRevision) {
        return;
      }
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  @override
  void dispose() {
    _request++;
    _changes?.cancel();
    _sessions?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _appointments, _loading, _error, _load);
}
