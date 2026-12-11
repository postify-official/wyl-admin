import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';

/// Shared by the list and the detail page.
Future<void> toggleBlock(BuildContext context, WidgetRef ref, Passenger p) async {
  if (p.blocked) {
    final ok = await confirmDialog(
      context,
      title: 'Unblock ${p.fullName}?',
      message: 'The customer can book rides again.',
      confirmLabel: 'Unblock',
    );
    if (!ok || !context.mounted) return;
    await runAction(context, () => ref.read(repoProvider).setPassengerBlocked(p, false), '${p.fullName} unblocked');
  } else {
    final reason = await reasonDialog(
      context,
      title: 'Block ${p.fullName}?',
      message:
          'The customer is marked as blocked. Make sure your Firestore rules / passenger app enforce the "blocked" flag (see README).',
      confirmLabel: 'Block customer',
      suggestions: const ['Abusive behaviour', 'Fraud / chargebacks', 'Repeated no-shows', 'Safety report'],
    );
    if (reason == null || !context.mounted) return;
    await runAction(context, () => ref.read(repoProvider).setPassengerBlocked(p, true, reason: reason), '${p.fullName} blocked');
  }
}

enum _Filter { all, active, blocked }

class CustomersPage extends ConsumerStatefulWidget {
  const CustomersPage({super.key});

  @override
  ConsumerState<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends ConsumerState<CustomersPage> {
  String _query = '';
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(passengersProvider);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PageHeader(title: 'Customers', subtitle: 'Passengers registered in the WYL app'),
          Expanded(
            child: AsyncView<List<Passenger>>(
              value: async,
              builder: (all) {
                final q = _query.trim().toLowerCase();
                final rows = all.where((p) {
                  if (_filter == _Filter.active && p.blocked) return false;
                  if (_filter == _Filter.blocked && !p.blocked) return false;
                  if (q.isEmpty) return true;
                  return [p.fullName, p.email, p.phone, p.id].any((s) => s.toLowerCase().contains(q));
                }).toList()
                  ..sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
                final blocked = all.where((p) => p.blocked).length;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SearchField(hint: 'Search name, phone or email', onChanged: (v) => setState(() => _query = v)),
                    const SizedBox(height: 14),
                    ChoiceBar<_Filter>(
                      options: [
                        (_Filter.all, 'All (${all.length})'),
                        (_Filter.active, 'Active (${all.length - blocked})'),
                        (_Filter.blocked, 'Blocked ($blocked)'),
                      ],
                      selected: _filter,
                      onSelected: (v) => setState(() => _filter = v),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: rows.isEmpty
                          ? const EmptyState(icon: Icons.people_outline_rounded, title: 'No customers found', message: 'Try another search or filter.')
                          : DataGrid<Passenger>(
                              minWidth: 900,
                              onTap: (p) => context.go('/customers/${p.id}'),
                              columns: [
                                GridColumn('Customer', flex: 4, (p) => Row(children: [
                                      Avatar(initials: p.initials, url: p.photoUrl, radius: 18),
                                      const SizedBox(width: 12),
                                      Expanded(child: TwoLine(p.fullName, p.email)),
                                    ])),
                                GridColumn('Phone', flex: 3, (p) => Text(p.phone.isEmpty ? '-' : p.phone)),
                                GridColumn('Language', flex: 2, (p) => Text(p.language == 'nb' ? 'Norsk' : 'English')),
                                GridColumn('Joined', flex: 2, (p) => Text(fmtDate(p.createdAt))),
                                GridColumn('Status', flex: 2, (p) => p.blocked
                                    ? StatusChip('Blocked', Brand.danger, dense: true)
                                    : StatusChip('Active', Brand.success, dense: true)),
                                GridColumn('', width: 56, (p) => IconButton(
                                      tooltip: p.blocked ? 'Unblock' : 'Block',
                                      onPressed: () => toggleBlock(context, ref, p),
                                      icon: Icon(p.blocked ? Icons.lock_open_rounded : Icons.block_rounded,
                                          size: 20, color: p.blocked ? Brand.success : Brand.danger),
                                    )),
                              ],
                              rows: rows,
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text('${rows.length} of ${all.length} customers${all.length >= 1000 ? ' (first 1000 loaded, use search)' : ''}',
                          style: TextStyle(color: context.c.muted)),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
