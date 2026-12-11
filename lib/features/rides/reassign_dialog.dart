import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/utils/geo.dart';
import '../../data/models/applicant.dart';
import '../../data/models/fare_config.dart';
import '../../data/models/live_driver.dart';
import '../../data/models/ride.dart';
import '../../data/repositories/driver_repository.dart';
import '../../data/repositories/live_repository.dart';
import '../../data/repositories/ride_repository.dart';
import '../../shared/widgets/avatar.dart';
import '../../shared/widgets/dialogs.dart';
import '../../shared/widgets/fields.dart';
import '../../shared/widgets/states.dart';

class _Candidate {
  _Candidate(this.driver, this.live, this.km);
  final Applicant driver;
  final LiveDriver live;
  final double km;
}

/// Lists drivers who are online, free, approved and able to take the ride's
/// category, nearest to the pickup first.
Future<void> showReassignDialog(BuildContext context, Ride ride) =>
    showDialog<void>(
      context: context,
      builder: (_) => MultiProvider(
        providers: [
          Provider<RideRepository>.value(value: context.read<RideRepository>()),
          Provider<DriverRepository>.value(
            value: context.read<DriverRepository>(),
          ),
          Provider<LiveRepository>.value(value: context.read<LiveRepository>()),
        ],
        child: _ReassignDialog(ride: ride),
      ),
    );

class _ReassignDialog extends StatefulWidget {
  const _ReassignDialog({required this.ride});
  final Ride ride;

  @override
  State<_ReassignDialog> createState() => _ReassignDialogState();
}

class _ReassignDialogState extends State<_ReassignDialog> {
  late final Stream<List<LiveDriver>> _live;
  late final Stream<List<Applicant>> _drivers;
  final _reason = TextEditingController(text: 'Reassigned by support');
  String? _selected;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _live = context.read<LiveRepository>().watchOnlineDrivers();
    _drivers = context.read<DriverRepository>().watchApplicants(
      ApplicantKind.driver,
    );
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  List<_Candidate> _candidates(List<LiveDriver> live, List<Applicant> drivers) {
    final now = DateTime.now();
    final byId = {for (final d in drivers) d.id: d};
    final ride = widget.ride;
    final out = <_Candidate>[];
    for (final l in live) {
      final d = byId[l.uid];
      if (d == null || !d.isActive) continue;
      if (!l.isLive(now) || l.busy || l.uid == ride.driverId) continue;
      if (l.categories.isNotEmpty && !l.categories.contains(ride.category))
        continue;
      final km = ride.pickup.hasLocation
          ? haversineKm(
              l.position.latitude,
              l.position.longitude,
              ride.pickup.point.latitude,
              ride.pickup.point.longitude,
            )
          : 0.0;
      out.add(_Candidate(d, l, km));
    }
    out.sort((a, b) => a.km.compareTo(b.km));
    return out;
  }

  Future<void> _assign(Applicant driver) async {
    final reason = _reason.text.trim().isEmpty
        ? 'Reassigned by support'
        : _reason.text.trim();
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      () => context.read<RideRepository>().reassignRide(
        widget.ride,
        driver,
        reason,
      ),
      success: 'Ride assigned to ${driver.name}.',
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text('Reassign ride', style: context.tsH2),
      content: SizedBox(
        width: 520,
        child: StreamBuilder<List<LiveDriver>>(
          stream: _live,
          builder: (context, liveSnap) => StreamBuilder<List<Applicant>>(
            stream: _drivers,
            builder: (context, drvSnap) {
              final err = liveSnap.error ?? drvSnap.error;
              if (err != null) return ErrorState(error: err);
              if (!liveSnap.hasData || !drvSnap.hasData) {
                return const LoadingState(height: 160);
              }
              final list = _candidates(liveSnap.data!, drvSnap.data!);
              final selected = list
                  .where((x) => x.driver.id == _selected)
                  .firstOrNull;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pick a free driver for ${categoryLabel(widget.ride.category)}. '
                    'The current driver is released and the passenger is told.',
                    style: context.tsSmall.copyWith(fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  if (list.isEmpty)
                    const SizedBox(
                      height: 150,
                      child: EmptyState(
                        icon: Icons.person_search_outlined,
                        title: 'No free driver right now',
                        message: 'Nobody who is online, approved and not on a trip can take this category.',
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, i) {
                          final cand = list[i];
                          final on = cand.driver.id == _selected;
                          return InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: _busy
                                ? null
                                : () => setState(
                                    () => _selected = cand.driver.id,
                                  ),
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: on ? c.primarySoft : c.surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: on ? c.primary : c.border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Avatar(
                                    name: cand.driver.name,
                                    url: cand.driver.photoUrl,
                                    size: 38,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          cand.driver.name,
                                          style: context.tsBodyStrong,
                                        ),
                                        Text(
                                          [
                                                cand.driver.vehicle.title,
                                                cand.driver.vehicle.plate,
                                              ]
                                              .where((s) => s.isNotEmpty)
                                              .join(' · '),
                                          style: context.tsSmall,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    widget.ride.pickup.hasLocation
                                        ? Fmt.km(cand.km)
                                        : '',
                                    style: context.tsNum.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(
                                    on
                                        ? Icons.check_circle_rounded
                                        : Icons.circle_outlined,
                                    color: on ? c.primary : c.muted,
                                    size: 20,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _reason,
                    style: context.tsBody,
                    decoration: fieldDecoration(
                      context,
                      label: 'Reason (kept in the activity log)',
                      dense: true,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => Navigator.pop(context),
                            child: const Text('Cancel'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: (_busy || selected == null)
                                ? null
                                : () => _assign(selected.driver),
                            child: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Assign driver'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
