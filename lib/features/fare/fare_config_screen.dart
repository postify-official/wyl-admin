import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../data/models/fare_config.dart';
import '../../data/repositories/config_repository.dart';
import '../../shared/widgets/dialogs.dart';
import '../../shared/widgets/fields.dart';
import '../../shared/widgets/key_value.dart';
import '../../shared/widgets/page_scaffold.dart';
import '../../shared/widgets/panel.dart';
import '../../shared/widgets/states.dart';

/// Edit `config/pricing`: base fare, per-km rate and commission (plus the
/// other numbers the passenger app reads from the same document).
class FareConfigScreen extends StatefulWidget {
  const FareConfigScreen({super.key});

  @override
  State<FareConfigScreen> createState() => _FareConfigScreenState();
}

class _FareConfigScreenState extends State<FareConfigScreen> {
  final _form = GlobalKey<FormState>();
  final _c = <String, TextEditingController>{};
  final _distance = TextEditingController(text: '8');
  final _minutes = TextEditingController(text: '18');

  StreamSubscription<FareConfig>? _sub;
  FareConfig? _remote;
  Object? _error;
  bool _dirty = false;
  bool _saving = false;
  String _category = 'economy';

  static const _tariffFields = [
    'base',
    'perKm',
    'perMin',
    'minFare',
    'bookingFee',
  ];

  @override
  void initState() {
    super.initState();
    for (final cat in kRideCategories) {
      for (final f in _tariffFields) {
        _c['$cat.$f'] = TextEditingController();
      }
    }
    for (final k in const [
      'commission',
      'surge',
      'surgeCap',
      'night',
      'weekendNight',
      'peak',
      'airport',
      'traffic',
      'freeCancel',
      'cancelEnRoute',
      'cancelArrived',
    ]) {
      _c[k] = TextEditingController();
    }
    _sub = context.read<ConfigRepository>().watchFareConfig().listen(
      (cfg) {
        _remote = cfg;
        if (!_dirty) _fill(cfg);
        if (mounted) setState(() => _error = null);
      },
      onError: (Object e) {
        if (mounted) setState(() => _error = e);
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    for (final c in _c.values) {
      c.dispose();
    }
    _distance.dispose();
    _minutes.dispose();
    super.dispose();
  }

  static String _fmt(double v) {
    final r = double.parse(v.toStringAsFixed(2));
    return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toString();
  }

  void _fill(FareConfig cfg) {
    for (final cat in kRideCategories) {
      final t = cfg.tariffs[cat]!;
      _c['$cat.base']!.text = _fmt(t.base);
      _c['$cat.perKm']!.text = _fmt(t.perKm);
      _c['$cat.perMin']!.text = _fmt(t.perMin);
      _c['$cat.minFare']!.text = _fmt(t.minFare);
      _c['$cat.bookingFee']!.text = _fmt(t.bookingFee);
    }
    _c['commission']!.text = _fmt(cfg.commission * 100);
    _c['surge']!.text = _fmt(cfg.surge);
    _c['surgeCap']!.text = _fmt(cfg.surgeCap);
    _c['night']!.text = _fmt(cfg.nightMultiplier);
    _c['weekendNight']!.text = _fmt(cfg.weekendNightMultiplier);
    _c['peak']!.text = _fmt(cfg.peakMultiplier);
    _c['airport']!.text = _fmt(cfg.airportFee);
    _c['traffic']!.text = _fmt(cfg.trafficFactorPeak);
    _c['freeCancel']!.text = cfg.freeCancelSeconds.toString();
    _c['cancelEnRoute']!.text = _fmt(cfg.cancelFeeEnRoute);
    _c['cancelArrived']!.text = _fmt(cfg.cancelFeeArrived);
  }

  double? _num(String key) =>
      double.tryParse(_c[key]!.text.trim().replaceAll(',', '.'));

  /// Current form as a config. Unparsable fields fall back to the saved
  /// value, so the preview never breaks while someone is typing.
  FareConfig _read() {
    final base = _remote ?? FareConfig.defaults;
    double v(String key, double fallback) => _num(key) ?? fallback;
    final cap = v(
      'surgeCap',
      base.surgeCap,
    ).clamp(1.0, FareConfig.maxSurgeCap).toDouble();
    return FareConfig(
      tariffs: {
        for (final cat in kRideCategories)
          cat: Tariff(
            base: v('$cat.base', base.tariffs[cat]!.base),
            perKm: v('$cat.perKm', base.tariffs[cat]!.perKm),
            perMin: v('$cat.perMin', base.tariffs[cat]!.perMin),
            minFare: v('$cat.minFare', base.tariffs[cat]!.minFare),
            bookingFee: v('$cat.bookingFee', base.tariffs[cat]!.bookingFee),
          ),
      },
      commission: (v('commission', base.commission * 100) / 100)
          .clamp(0.0, FareConfig.maxCommission)
          .toDouble(),
      surge: v('surge', base.surge).clamp(1.0, cap).toDouble(),
      surgeCap: cap,
      nightMultiplier: v('night', base.nightMultiplier),
      weekendNightMultiplier: v('weekendNight', base.weekendNightMultiplier),
      peakMultiplier: v('peak', base.peakMultiplier),
      airportFee: v('airport', base.airportFee),
      trafficFactorPeak: v('traffic', base.trafficFactorPeak),
      freeCancelSeconds: v(
        'freeCancel',
        base.freeCancelSeconds.toDouble(),
      ).round(),
      cancelFeeEnRoute: v('cancelEnRoute', base.cancelFeeEnRoute),
      cancelFeeArrived: v('cancelArrived', base.cancelFeeArrived),
    );
  }

  void _touch() => setState(() => _dirty = true);

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) {
      showToast(context, 'Fix the highlighted fields first.', error: true);
      return;
    }
    // Category tabs only build the visible fields, so check the others here.
    for (final cat in kRideCategories) {
      for (final f in _tariffFields) {
        if (_money(_c['$cat.$f']!.text) != null) {
          setState(() => _category = cat);
          showToast(
            context,
            'Check the ${categoryLabel(cat)} prices: every field needs a number.',
            error: true,
          );
          return;
        }
      }
    }
    final before = _remote ?? FareConfig.defaults;
    final next = _read();
    final changes = ConfigRepository.describeChanges(before, next);
    if (changes.isEmpty) {
      showToast(context, 'Nothing has changed.');
      setState(() => _dirty = false);
      return;
    }
    final ok = await confirmAction(
      context,
      title: 'Publish new prices?',
      message:
          'These apply to every new booking right away. Rides that are '
          'already booked keep their price.\n\n'
          '${changes.map((c) => '• $c').join('\n')}',
      confirmLabel: 'Publish',
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final repo = context.read<ConfigRepository>();
    final done = await runAction(
      context,
      () => repo.saveFareConfig(before, next),
      success: 'Prices published.',
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (done) _dirty = false;
    });
  }

  void _discard() {
    final r = _remote;
    if (r != null) _fill(r);
    setState(() => _dirty = false);
  }

  // ----- validators

  String? _money(String? v, {double max = 5000}) {
    final n = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
    if (n == null) return 'Enter a number';
    if (n < 0) return 'Cannot be negative';
    if (n > max) return 'Too high';
    return null;
  }

  String? _range(String? v, double min, double max) {
    final n = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
    if (n == null) return 'Enter a number';
    if (n < min || n > max) return 'Between ${_fmt(min)} and ${_fmt(max)}';
    return null;
  }

  Widget _field(
    String key,
    String label, {
    String? prefix,
    String? suffix,
    String? helper,
    String? Function(String?)? validator,
  }) => AppTextField(
    controller: _c[key]!,
    label: label,
    prefixText: prefix,
    suffixText: suffix,
    helper: helper,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    onChanged: (_) => _touch(),
    validator: validator ?? _money,
  );

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      title: 'Fare settings',
      subtitle: 'Prices and commission used by the passenger and driver apps. All amounts in NOK incl. VAT.',
      actions: [
        if (_dirty)
          TextButton(
            onPressed: _saving ? null : _discard,
            child: const Text('Discard changes'),
          ),
        FilledButton.icon(
          onPressed: (_dirty && !_saving) ? _save : null,
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.publish_rounded, size: 18),
          label: const Text('Review and publish'),
        ),
      ],
      maxWidth: 1100,
      child: _error != null
          ? ErrorState(error: _error!)
          : _remote == null
          ? const LoadingState()
          : Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _commission(context),
                  const SizedBox(height: 20),
                  _prices(context),
                  const SizedBox(height: 20),
                  _preview(context),
                  const SizedBox(height: 20),
                  _multipliers(context),
                  const SizedBox(height: 20),
                  _cancellation(context),
                ],
              ),
            ),
    );
  }

  Widget _commission(BuildContext context) {
    final cfg = _read();
    final sample = cfg.preview(category: 'economy', km: 10, minutes: 20);
    return Panel(
      title: 'Platform commission',
      subtitle: 'The share of every fare that the platform keeps.',
      child: LayoutBuilder(
        builder: (context, cons) {
          final field = SizedBox(
            width: 200,
            child: _field(
              'commission',
              'Commission',
              suffix: '%',
              helper: 'Allowed range 0–50%',
              validator: (v) => _range(v, 0, 50),
            ),
          );
          final example = Expanded(
            child: Text(
              'Example: on a ${Fmt.money(sample.fare)} ride the driver earns '
              '${Fmt.money(sample.driverEarning)} and the platform keeps ${Fmt.money(sample.commission)}.',
              style: context.tsBody,
            ),
          );
          if (cons.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                field,
                const SizedBox(height: 12),
                Text(
                  'Example: on a ${Fmt.money(sample.fare)} ride the driver earns '
                  '${Fmt.money(sample.driverEarning)} and the platform keeps ${Fmt.money(sample.commission)}.',
                  style: context.tsBody,
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [field, const SizedBox(width: 24), example],
          );
        },
      ),
    );
  }

  Widget _prices(BuildContext context) {
    final cat = _category;
    return Panel(
      title: 'Prices per category',
      subtitle: 'fare = (base + per km × distance + per minute × time) × demand, plus booking fee, never below the minimum.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UnderlineTabs<String>(
            value: cat,
            options: {for (final c in kRideCategories) c: categoryLabel(c)},
            onChanged: (v) => setState(() => _category = v),
          ),
          const SizedBox(height: 20),
          KVGrid(
            columns: 3,
            children: [
              _field('$cat.base', 'Base fare', prefix: 'kr '),
              _field('$cat.perKm', 'Rate per km', prefix: 'kr '),
              _field('$cat.perMin', 'Rate per minute', prefix: 'kr '),
              _field('$cat.minFare', 'Minimum fare', prefix: 'kr '),
              _field('$cat.bookingFee', 'Booking fee', prefix: 'kr '),
            ],
          ),
        ],
      ),
    );
  }

  Widget _preview(BuildContext context) {
    final cfg = _read();
    final km = double.tryParse(_distance.text.replaceAll(',', '.')) ?? 0;
    final min = int.tryParse(_minutes.text) ?? 0;
    final c = context.c;
    return Panel(
      title: 'Price preview',
      subtitle: 'Uses the numbers above, including unsaved edits. Time-of-day and airport extras are not included.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 150,
                child: AppTextField(
                  controller: _distance,
                  label: 'Distance',
                  suffixText: 'km',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              SizedBox(
                width: 150,
                child: AppTextField(
                  controller: _minutes,
                  label: 'Duration',
                  suffixText: 'min',
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: c.border),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                _previewRow(
                  context,
                  'Category',
                  'Passenger pays',
                  'Driver earns',
                  'Platform',
                  header: true,
                ),
                for (final cat in kRideCategories)
                  _previewRow(
                    context,
                    categoryLabel(cat),
                    Fmt.money(
                      cfg.preview(category: cat, km: km, minutes: min).fare,
                    ),
                    Fmt.money(
                      cfg
                          .preview(category: cat, km: km, minutes: min)
                          .driverEarning,
                    ),
                    Fmt.money(
                      cfg
                          .preview(category: cat, km: km, minutes: min)
                          .commission,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _previewRow(
    BuildContext context,
    String a,
    String b,
    String c1,
    String d, {
    bool header = false,
  }) {
    final style = header ? context.tsLabel : context.tsNum;
    Widget cell(String t, {bool alignEnd = true, bool strong = false}) =>
        Expanded(
          child: Text(
            t,
            textAlign: alignEnd ? TextAlign.end : TextAlign.start,
            style: strong ? style.copyWith(fontWeight: FontWeight.w600) : style,
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: header ? context.c.surfaceAlt : null,
        border: header
            ? null
            : Border(top: BorderSide(color: context.c.border)),
      ),
      child: Row(
        children: [
          cell(a, alignEnd: false, strong: !header),
          cell(b, strong: !header),
          cell(c1),
          cell(d),
        ],
      ),
    );
  }

  Widget _multipliers(BuildContext context) => Panel(
    title: 'Demand and time-of-day',
    subtitle: 'Multipliers of 1.00 mean no change. Surge is the manual "high demand" switch.',
    child: KVGrid(
      columns: 3,
      children: [
        _field(
          'surge',
          'Surge now',
          prefix: '× ',
          helper: 'Normal = 1',
          validator: (v) => _range(v, 1, 3),
        ),
        _field(
          'surgeCap',
          'Surge cap',
          prefix: '× ',
          helper: 'Highest allowed, up to 3',
          validator: (v) => _range(v, 1, 3),
        ),
        _field(
          'peak',
          'Rush hour',
          prefix: '× ',
          helper: 'Weekdays 07–09, 15:30–17:30',
          validator: (v) => _range(v, 1, 5),
        ),
        _field(
          'night',
          'Night',
          prefix: '× ',
          helper: '22:00–06:00',
          validator: (v) => _range(v, 1, 5),
        ),
        _field(
          'weekendNight',
          'Weekend night',
          prefix: '× ',
          helper: 'Fri/Sat after 22:00, Sat/Sun before 05:00',
          validator: (v) => _range(v, 1, 5),
        ),
        _field(
          'traffic',
          'Traffic factor (rush hour)',
          prefix: '× ',
          helper: 'Longer expected duration',
          validator: (v) => _range(v, 1, 3),
        ),
        _field(
          'airport',
          'Airport fee',
          prefix: 'kr ',
          helper: 'Pickup or drop-off at Gardermoen',
        ),
      ],
    ),
  );

  Widget _cancellation(BuildContext context) => Panel(
    title: 'Cancellation',
    subtitle: 'What a passenger pays for cancelling after a driver accepted.',
    child: KVGrid(
      columns: 3,
      children: [
        AppTextField(
          controller: _c['freeCancel']!,
          label: 'Free cancellation window',
          suffixText: 'seconds',
          helper: 'After a driver accepts',
          keyboardType: TextInputType.number,
          onChanged: (_) => _touch(),
          validator: (v) {
            final n = int.tryParse((v ?? '').trim());
            if (n == null || n < 0 || n > 3600) return 'Whole seconds, 0–3600';
            return null;
          },
        ),
        _field('cancelEnRoute', 'Fee, driver on the way', prefix: 'kr '),
        _field('cancelArrived', 'Fee, driver arrived', prefix: 'kr '),
      ],
    ),
  );
}
