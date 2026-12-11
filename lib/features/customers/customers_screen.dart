import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/models/customer.dart';
import '../../data/repositories/customer_repository.dart';
import '../../shared/widgets/avatar.dart';
import '../../shared/widgets/dialogs.dart';
import '../../shared/widgets/fields.dart';
import '../../shared/widgets/page_scaffold.dart';
import '../../shared/widgets/responsive_table.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/status_chip.dart';

/// Shared by the list and the detail page.
Future<void> blockCustomerFlow(
  BuildContext context,
  Customer c, {
  bool hasActiveRide = false,
}) async {
  final repo = context.read<CustomerRepository>();
  final reason = await askReason(
    context,
    title: 'Block ${c.name}?',
    message:
        'The customer can no longer request rides.'
        '${hasActiveRide ? '\n\nThey have a ride running right now. Blocking does not cancel it; cancel it from the ride page if needed.' : ''}',
    confirmLabel: 'Block customer',
    suggestions: const [
      'Abusive behaviour towards drivers',
      'Repeated no-shows',
      'Payment fraud suspected',
      'Fake bookings',
    ],
  );
  if (reason == null || !context.mounted) return;
  await runAction(
    context,
    () => repo.block(c, reason),
    success: '${c.name} blocked.',
  );
}

Future<void> unblockCustomerFlow(BuildContext context, Customer c) async {
  final repo = context.read<CustomerRepository>();
  final ok = await confirmAction(
    context,
    title: 'Unblock ${c.name}?',
    message: 'The customer can request rides again.',
    confirmLabel: 'Unblock',
  );
  if (!ok || !context.mounted) return;
  await runAction(
    context,
    () => repo.unblock(c),
    success: '${c.name} unblocked.',
  );
}

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  late final Stream<List<Customer>> _stream;
  String _query = '';
  bool _blockedOnly = false;

  @override
  void initState() {
    super.initState();
    _stream = context.read<CustomerRepository>().watchCustomers();
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'Customers',
      subtitle: 'Find a passenger, check their account and block or unblock.',
      child: StreamView<List<Customer>>(
        stream: _stream,
        builder: (context, all) {
          final q = _query.trim().toLowerCase();
          final blocked = all.where((c) => c.blocked).length;
          final list =
              all
                  .where(
                    (c) =>
                        (!_blockedOnly || c.blocked) &&
                        (q.isEmpty || c.searchText.contains(q)),
                  )
                  .toList()
                ..sort(
                  (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
                    a.createdAt ?? DateTime(2000),
                  ),
                );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SearchField(
                    hint: 'Search name, phone, email or id',
                    width: 340,
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  FilterChip(
                    label: Text('Blocked only  $blocked'),
                    selected: _blockedOnly,
                    showCheckmark: false,
                    onSelected: (v) => setState(() => _blockedOnly = v),
                  ),
                  Text(
                    '${Fmt.number(all.length)} customers',
                    style: context.tsSmall,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ResponsiveTable<Customer>(
                items: list,
                resetKey: '$_query$_blockedOnly',
                onTap: (c) => context.go(Routes.customer(c.id)),
                emptyIcon: Icons.people_outline_rounded,
                emptyTitle: 'No customers found',
                emptyMessage: 'Check the spelling or clear the filter.',
                columns: [
                  TableColumn(
                    label: 'Customer',
                    flex: 3,
                    cell: (context, c) => Row(
                      children: [
                        Avatar(name: c.name, size: 34),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.tsBodyStrong,
                              ),
                              Text(
                                c.email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.tsSmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  TableColumn(
                    label: 'Phone',
                    flex: 2,
                    cell: (context, c) => Text(c.phone, style: context.tsNum),
                  ),
                  TableColumn(
                    label: 'Joined',
                    width: 120,
                    cell: (context, c) =>
                        Text(Fmt.date(c.createdAt), style: context.tsSmall),
                  ),
                  TableColumn(
                    label: 'Status',
                    width: 110,
                    cell: (context, c) => c.blocked
                        ? const StatusChip('Blocked', Tone.bad)
                        : const StatusChip('Active', Tone.good),
                  ),
                  TableColumn(
                    label: '',
                    width: 100,
                    alignment: Alignment.centerRight,
                    cell: (context, c) => TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: c.blocked
                            ? context.c.primary
                            : context.c.bad,
                      ),
                      onPressed: () => c.blocked
                          ? unblockCustomerFlow(context, c)
                          : blockCustomerFlow(context, c),
                      child: Text(c.blocked ? 'Unblock' : 'Block'),
                    ),
                  ),
                ],
                compactBuilder: (context, c) => Row(
                  children: [
                    Avatar(name: c.name, size: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.tsBodyStrong,
                          ),
                          Text(c.phone, style: context.tsSmall),
                        ],
                      ),
                    ),
                    if (c.blocked) const StatusChip('Blocked', Tone.bad),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
