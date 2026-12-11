import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';

const _tariffFields = [
  ('base', 'Base fare', 'kr'),
  ('perKm', 'Per km', 'kr'),
  ('perMin', 'Per minute', 'kr'),
  ('minFare', 'Minimum fare', 'kr'),
  ('bookingFee', 'Booking fee', 'kr'),
];

class FareConfigPage extends ConsumerStatefulWidget {
  const FareConfigPage({super.key});

  @override
  ConsumerState<FareConfigPage> createState() => _FareConfigPageState();
}

class _FareConfigPageState extends ConsumerState<FareConfigPage> {
  final Map<String, Map<String, TextEditingController>> _tariff = {
    for (final c in RideCategories.all)
      c: {for (final f in _tariffFields) f.$1: TextEditingController()},
  };
  final Map<String, TextEditingController> _s = {
    for (final k in [
      'commission',
      'surge',
      'surgeCap',
      'airportFee',
      'night',
      'weekendNight',
      'peak',
      'traffic',
      'freeCancel',
      'feeEnRoute',
      'feeArrived',
    ])
      k: TextEditingController(),
  };

  // Preview inputs
  String _pvCategory = 'economy';
  String _pvTime = 'normal';
  bool _pvAirport = false;
  final _pvKm = TextEditingController(text: '10');
  final _pvMin = TextEditingController(text: '18');

  bool _loaded = false;
  bool _dirty = false;
  bool _saving = false;
  PricingConfig _remote = PricingConfig.defaults;

  @override
  void dispose() {
    for (final m in _tariff.values) {
      for (final c in m.values) {
        c.dispose();
      }
    }
    for (final c in _s.values) {
      c.dispose();
    }
    _pvKm.dispose();
    _pvMin.dispose();
    super.dispose();
  }

  String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  void _load(PricingConfig c) {
    _remote = c;
    for (final cat in RideCategories.all) {
      final t = c.tariffs[cat]!;
      final ctr = _tariff[cat]!;
      ctr['base']!.text = _fmt(t.base);
      ctr['perKm']!.text = _fmt(t.perKm);
      ctr['perMin']!.text = _fmt(t.perMin);
      ctr['minFare']!.text = _fmt(t.minFare);
      ctr['bookingFee']!.text = _fmt(t.bookingFee);
    }
    _s['commission']!.text = _fmt(double.parse((c.commission * 100).toStringAsFixed(2)));
    _s['surge']!.text = _fmt(c.surge);
    _s['surgeCap']!.text = _fmt(c.surgeCap);
    _s['airportFee']!.text = _fmt(c.airportFee);
    _s['night']!.text = _fmt(c.nightMultiplier);
    _s['weekendNight']!.text = _fmt(c.weekendNightMultiplier);
    _s['peak']!.text = _fmt(c.peakMultiplier);
    _s['traffic']!.text = _fmt(c.trafficFactorPeak);
    _s['freeCancel']!.text = '${c.freeCancelSeconds}';
    _s['feeEnRoute']!.text = _fmt(c.cancelFeeEnRoute);
    _s['feeArrived']!.text = _fmt(c.cancelFeeArrived);
    _loaded = true;
    _dirty = false;
  }

  double? _num(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  /// Builds the config from the form. Returns an error text instead when
  /// something is wrong.
  (PricingConfig?, String?) _build() {
    String? err;
    double need(TextEditingController c, String label, {double min = 0, double? max}) {
      final v = _num(c);
      if (v == null) {
        err ??= '$label must be a number.';
        return 0;
      }
      if (v < min || (max != null && v > max)) {
        err ??= max == null
            ? '$label must be at least ${_fmt(min)}.'
            : '$label must be between ${_fmt(min)} and ${_fmt(max)}.';
      }
      return v;
    }

    final tariffs = <String, Tariff>{};
    for (final cat in RideCategories.all) {
      final c = _tariff[cat]!;
      final name = capitalize(cat);
      tariffs[cat] = Tariff(
        base: need(c['base']!, '$name base fare'),
        perKm: need(c['perKm']!, '$name price per km'),
        perMin: need(c['perMin']!, '$name price per minute'),
        minFare: need(c['minFare']!, '$name minimum fare'),
        bookingFee: need(c['bookingFee']!, '$name booking fee'),
      );
    }
    final cap = need(_s['surgeCap']!, 'Surge cap', min: 1, max: 3);
    final config = PricingConfig(
      tariffs: tariffs,
      commission: need(_s['commission']!, 'Commission', max: 50) / 100,
      surgeCap: cap,
      surge: need(_s['surge']!, 'Surge multiplier', min: 1, max: cap < 1 ? 1 : cap),
      airportFee: need(_s['airportFee']!, 'Airport fee'),
      nightMultiplier: need(_s['night']!, 'Night multiplier', min: 1, max: 3),
      weekendNightMultiplier: need(_s['weekendNight']!, 'Weekend night multiplier', min: 1, max: 3),
      peakMultiplier: need(_s['peak']!, 'Busy-time multiplier', min: 1, max: 3),
      trafficFactorPeak: need(_s['traffic']!, 'Traffic factor', min: 1, max: 3),
      freeCancelSeconds: need(_s['freeCancel']!, 'Free cancellation time').round(),
      cancelFeeEnRoute: need(_s['feeEnRoute']!, 'Cancel fee (driver on the way)'),
      cancelFeeArrived: need(_s['feeArrived']!, 'Cancel fee (driver arrived)'),
    );
    return err == null ? (config, null) : (null, err);
  }

  Future<void> _save() async {
    final (config, error) = _build();
    if (config == null) {
      showSnack(context, error ?? 'Check the values.', error: true);
      return;
    }
    final ok = await confirmDialog(
      context,
      title: 'Publish new prices?',
      message:
          'New ride requests use these prices immediately in both apps.\n\n'
          'Commission: ${(config.commission * 100).toStringAsFixed(1)}%   ·   Surge: ×${_fmt(config.surge)}\n'
          'Economy: kr ${_fmt(config.tariffs['economy']!.base)} + ${_fmt(config.tariffs['economy']!.perKm)}/km + ${_fmt(config.tariffs['economy']!.perMin)}/min',
      confirmLabel: 'Publish',
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final done = await runAction(context, () => ref.read(repoProvider).savePricing(config), 'Prices published');
    if (mounted) {
      setState(() {
        _saving = false;
        if (done) _dirty = false;
      });
    }
  }

  void _changed() => setState(() => _dirty = true);

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(pricingProvider);
    ref.listen<AsyncValue<PricingConfig>>(pricingProvider, (prev, next) {
      next.whenData((c) {
        if (!_dirty) setState(() => _load(c));
      });
    });
    final data = async.valueOrNull;
    if (data != null && !_loaded) _load(data);

    if (!_loaded) {
      return async.hasError
          ? EmptyState(icon: Icons.error_outline_rounded, title: 'Could not load pricing', message: friendlyError(async.error!))
          : const Center(child: CircularProgressIndicator());
    }

    return PageScroll(children: [
      PageHeader(
        title: 'Fare configuration',
        subtitle: 'Live pricing used by the passenger and driver apps (config/pricing)',
        actions: [
          if (_dirty)
            OutlinedButton(
              onPressed: _saving ? null : () => setState(() => _load(_remote)),
              child: const Text('Discard changes'),
            ),
          FilledButton.icon(
            onPressed: (_dirty && !_saving) ? _save : null,
            icon: _saving
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.publish_rounded, size: 18),
            label: const Text('Publish prices'),
          ),
        ],
      ),
      if (!_remote.exists)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Brand.warning.withOpacity(0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Brand.warning.withOpacity(0.3)),
            ),
            child: const Row(children: [
              Icon(Icons.info_outline_rounded, color: Brand.warning),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                    'There is no config/pricing document yet, so the apps use their built-in default prices (shown below). Publishing creates it.'),
              ),
            ]),
          ),
        ),
      TwoColumn(
        leftFlex: 3,
        rightFlex: 2,
        left: Column(children: [
          for (final cat in RideCategories.all) ...[
            Panel(
              title: '${capitalize(cat)} tariff',
              child: ResponsiveGrid(minTileWidth: 140, spacing: 12, children: [
                for (final f in _tariffFields)
                  _NumField(controller: _tariff[cat]![f.$1]!, label: f.$2, suffix: f.$3, onChanged: _changed),
              ]),
            ),
            const SizedBox(height: 16),
          ],
        ]),
        right: Column(children: [
          Panel(
            title: 'Commission and demand',
            child: Column(children: [
              _NumField(controller: _s['commission']!, label: 'Platform commission', suffix: '%', helper: 'Share of every fare kept by the platform (0-50%).', onChanged: _changed),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _NumField(controller: _s['surge']!, label: 'Surge now', suffix: '×', helper: '1 = normal', onChanged: _changed)),
                const SizedBox(width: 12),
                Expanded(child: _NumField(controller: _s['surgeCap']!, label: 'Surge cap', suffix: '×', helper: 'Max 3', onChanged: _changed)),
              ]),
              const SizedBox(height: 14),
              _NumField(controller: _s['airportFee']!, label: 'Airport fee', suffix: 'kr', onChanged: _changed),
            ]),
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'Time-of-day multipliers',
            child: Column(children: [
              Row(children: [
                Expanded(child: _NumField(controller: _s['night']!, label: 'Night (22-06)', suffix: '×', onChanged: _changed)),
                const SizedBox(width: 12),
                Expanded(child: _NumField(controller: _s['weekendNight']!, label: 'Weekend night', suffix: '×', onChanged: _changed)),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _NumField(controller: _s['peak']!, label: 'Busy time', suffix: '×', helper: 'Weekday rush hours', onChanged: _changed)),
                const SizedBox(width: 12),
                Expanded(child: _NumField(controller: _s['traffic']!, label: 'Traffic factor', suffix: '×', onChanged: _changed)),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'Cancellation fees',
            child: Column(children: [
              _NumField(controller: _s['freeCancel']!, label: 'Free cancellation after accept', suffix: 'sec', onChanged: _changed),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _NumField(controller: _s['feeEnRoute']!, label: 'Driver on the way', suffix: 'kr', onChanged: _changed)),
                const SizedBox(width: 12),
                Expanded(child: _NumField(controller: _s['feeArrived']!, label: 'Driver arrived', suffix: 'kr', onChanged: _changed)),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
          _previewPanel(context),
        ]),
      ),
    ]);
  }

  // -------------------------------------------------------------- preview

  Widget _previewPanel(BuildContext context) {
    final (config, _) = _build();
    final km = _num(_pvKm) ?? 0;
    final minutes = (_num(_pvMin) ?? 0).round();

    Widget body;
    if (config == null) {
      body = Text('Fix the highlighted values above to see a preview.', style: TextStyle(color: context.c.muted));
    } else {
      final t = config.tariffs[_pvCategory]!;
      final timeMult = switch (_pvTime) {
        'peak' => config.peakMultiplier,
        'night' => config.nightMultiplier,
        'weekend' => config.weekendNightMultiplier,
        _ => 1.0,
      };
      final surge = config.surge.clamp(1.0, config.surgeCap).toDouble();
      final mult = double.parse((timeMult * surge).toStringAsFixed(2));
      final distancePart = t.perKm * km;
      final timePart = t.perMin * minutes;
      final plain = t.base + distancePart + timePart;
      final metered = plain * mult;
      final airport = _pvAirport ? config.airportFee : 0.0;
      final raw = metered + t.bookingFee + airport;
      final minApplied = raw < t.minFare;
      final total = (minApplied ? t.minFare : raw).round();
      final driver = (total * (1 - config.commission)).round();

      Widget line(String l, String v, {bool bold = false}) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Expanded(child: Text(l, style: TextStyle(color: bold ? null : context.c.muted, fontWeight: bold ? FontWeight.w700 : null))),
              Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, fontSize: bold ? 17 : null)),
            ]),
          );

      body = Column(children: [
        line('Base fare', fmtMoney(t.base)),
        line('Distance (${km.toStringAsFixed(1)} km)', fmtMoney(distancePart)),
        line('Time ($minutes min)', fmtMoney(timePart)),
        if (mult > 1) line('Rate multiplier ×${mult.toStringAsFixed(2)}', fmtMoney(metered - plain)),
        if (airport > 0) line('Airport fee', fmtMoney(airport)),
        line('Booking fee', fmtMoney(t.bookingFee)),
        if (minApplied) line('Minimum fare adjustment', fmtMoney(t.minFare - raw)),
        const Divider(height: 22),
        line('Passenger pays', fmtMoney(total), bold: true),
        line('Driver earns', fmtMoney(driver)),
        line('Platform share', fmtMoney(total - driver)),
      ]);
    }

    return Panel(
      title: 'Price preview',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              value: _pvCategory,
              decoration: const InputDecoration(labelText: 'Category'),
              items: [for (final c in RideCategories.all) DropdownMenuItem(value: c, child: Text(capitalize(c)))],
              onChanged: (v) => setState(() => _pvCategory = v ?? 'economy'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<String>(
              value: _pvTime,
              decoration: const InputDecoration(labelText: 'Time of day'),
              items: const [
                DropdownMenuItem(value: 'normal', child: Text('Normal')),
                DropdownMenuItem(value: 'peak', child: Text('Busy time')),
                DropdownMenuItem(value: 'night', child: Text('Night')),
                DropdownMenuItem(value: 'weekend', child: Text('Weekend night')),
              ],
              onChanged: (v) => setState(() => _pvTime = v ?? 'normal'),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _NumField(controller: _pvKm, label: 'Distance', suffix: 'km', onChanged: () => setState(() {}))),
          const SizedBox(width: 12),
          Expanded(child: _NumField(controller: _pvMin, label: 'Duration', suffix: 'min', onChanged: () => setState(() {}))),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Airport pickup / drop-off'),
          value: _pvAirport,
          onChanged: (v) => setState(() => _pvAirport = v),
        ),
        const SizedBox(height: 6),
        body,
        const SizedBox(height: 8),
        Text('Uses the same formula as the apps with the values currently typed in (not yet published).',
            style: TextStyle(color: context.c.muted, fontSize: 12)),
      ]),
    );
  }
}

class _NumField extends StatelessWidget {
  const _NumField({required this.controller, required this.label, required this.onChanged, this.suffix, this.helper});
  final TextEditingController controller;
  final String label;
  final String? suffix;
  final String? helper;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      onChanged: (_) => onChanged(),
      decoration: InputDecoration(labelText: label, suffixText: suffix, helperText: helper, helperMaxLines: 2),
    );
  }
}
