import 'package:flutter/material.dart';

import 'models.dart';
import 'settings.dart';
import 'theme.dart';
import 'widgets.dart';

class ClosureEvent {
  ClosureEvent.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        _name = j['name'] as String,
        closedAt = DateTime.parse(j['closedAt'] as String).toLocal(),
        lastNewsAt = DateTime.parse(j['lastNewsAt'] as String).toLocal(),
        openedAt = j['openedAt'] == null ? null : DateTime.parse(j['openedAt'] as String).toLocal(),
        title = plainTitle(j['title'] as String? ?? '');

  final String id, _name, title;
  final DateTime closedAt, lastNewsAt;
  final DateTime? openedAt;

  String get name => placeName(id, _name);

  bool touches(DateTime day) =>
      [closedAt, lastNewsAt, ?openedAt].any((t) => DateUtils.isSameDay(t, day));
}

class History {
  History(this.events, this.since);
  factory History.fromJson(Map<String, dynamic> j) => History(
        (j['events'] as List).cast<Map<String, dynamic>>().map(ClosureEvent.fromJson).toList(),
        j['since'] == null ? null : DateTime.parse(j['since'] as String).toLocal(),
      );

  final List<ClosureEvent> events;
  final DateTime? since;

  List<ClosureEvent> today(DateTime now) => [
        for (final e in events)
          if (e.touches(now)) e,
      ];

  List<ClosureEvent> lastDays(int days, DateTime now) => [
        for (final e in events)
          if (now.difference(e.closedAt).inHours < days * 24) e,
      ];

  int times(String id, int days, DateTime now) =>
      lastDays(days, now).where((e) => e.id == id).length;
}

/// "انقطعت اليوم 3 طرقات، وعادت واحدة..."
String todaySummary(List<ClosureEvent> events) {
  final all = events.map((e) => e.id).toSet().length;
  if (all == 0) {
    return tr('لا خبر اليوم عن طرقات مقطوعة.', 'No closures reported today.',
        "Aucune coupure signalée aujourd'hui.");
  }
  final open = events.where((e) => e.openedAt != null).map((e) => e.id).toSet().length;
  final first = tr('${roads(all)} في أخبار القطع اليوم.', '${roads(all)} in today’s closure news.',
      "${roads(all)} dans les coupures d'aujourd'hui.");
  return open == 0
      ? '$first ${tr('لا خبر عن إعادة فتح.', 'No news of any reopening.', 'Aucune réouverture annoncée.')}'
      : '$first ${tr('أعيد فتح: $open.', 'Reopened: $open.', 'Rouvertes : $open.')}';
}

String _two(int n) => n.toString().padLeft(2, '0');
String _hour(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';
String _day(DateTime t) => '${t.day}/${t.month}';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.load});
  final Future<History> Function() load;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<History> _data = widget.load();
  int _days = 1;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          backgroundColor: Sign.surface,
          title: Text(tr('ملخص الطرقات', 'Road summary', 'Résumé des routes'),
              style: TextStyle(
                  fontFamily: 'Plex', fontSize: 20, fontWeight: FontWeight.w700, color: Sign.text)),
        ),
        backgroundColor: Sign.surface,
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: 1, label: Text(tr('اليوم', 'Today', "Aujourd'hui"))),
                    ButtonSegment(value: 7, label: Text(tr('7 أيام', '7 days', '7 jours'))),
                    ButtonSegment(value: 30, label: Text(tr('30 يوماً', '30 days', '30 jours'))),
                  ],
                  selected: {_days},
                  onSelectionChanged: (v) => setState(() => _days = v.first),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder(
                future: _data,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return Center(
                      child: Column(mainAxisSize: MainAxisSize.min, spacing: 12, children: [
                        Text(tr('تعذّر تحميل الأرشيف', 'Could not load the archive',
                            "Impossible de charger l'archive")),
                        FilledButton(
                            onPressed: () => setState(() => _data = widget.load()),
                            child: Text(tr('حاول مجدداً', 'Try again', 'Réessayer'))),
                      ]),
                    );
                  }
                  final data = snap.data;
                  if (data == null) return const Center(child: CircularProgressIndicator());
                  return ListView(children: [
                    if (_days == 1) ..._today(data) else ..._period(data),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                      child: Text(
                          [
                            tr(
                                'من الأخبار فقط، وقد يفوتها قطع أو إعادة فتح.',
                                'From news only, so some closures and reopenings are missing.',
                                "D'après la presse seulement : des coupures et réouvertures manquent."),
                            if (data.since case final s?)
                              tr('يبدأ الأرشيف من ${_day(s)}/${s.year}.',
                                  'The archive starts on ${_day(s)}/${s.year}.',
                                  "L'archive commence le ${_day(s)}/${s.year}."),
                          ].join(' '),
                          style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.6)),
                    ),
                  ]);
                },
              ),
            ),
          ]),
        ),
      );

  List<Widget> _today(History data) {
    final events = data.today(DateTime.now());
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
        child: Text(todaySummary(events),
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w700, height: 1.5, color: Sign.text)),
      ),
      for (final e in events) _row(e, title: e.name),
    ];
  }

  List<Widget> _period(History data) {
    final now = DateTime.now();
    final byPlace = <String, List<ClosureEvent>>{};
    for (final e in data.lastDays(_days, now)) {
      (byPlace[e.id] ??= []).add(e);
    }
    final ranked = byPlace.values.toList()..sort((a, b) => b.length.compareTo(a.length));
    if (ranked.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Text(tr('لا قطع مسجّل في هذه الفترة.', 'No closures recorded in this period.',
              'Aucune coupure enregistrée sur cette période.')),
        ),
      ];
    }
    final most = ranked.first.length;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
        child: Text(tr('الأكثر قطعاً', 'Closed most often', 'Les plus souvent coupées'),
            style:
                TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.5, color: Sign.text)),
      ),
      for (final list in ranked)
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: PageStorageKey('$_days-${list.first.id}'),
            tilePadding: const EdgeInsets.symmetric(horizontal: 20),
            title: Row(children: [
              Expanded(
                  child: Text(list.first.name,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
              Text(times(list.length), style: TextStyle(fontSize: 15, color: Sign.muted)),
            ]),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: LinearProgressIndicator(
                value: list.length / most,
                minHeight: 6,
                color: Sign.red,
                backgroundColor: Sign.line,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            children: [for (final e in list) _row(e, title: _day(e.closedAt))],
          ),
        ),
    ];
  }

  Widget _row(ClosureEvent e, {required String title}) {
    final now = DateTime.now();
    final sameDay = DateUtils.isSameDay(e.closedAt, now) || _days != 1;
    final from = '${sameDay ? '' : '${_day(e.closedAt)} '}${_hour(e.closedAt)}';
    final recent = now.difference(e.lastNewsAt).inHours < 3;
    final state = e.openedAt != null
        ? tr('خبر القطع $from، وإعادة الفتح ${_hour(e.openedAt!)}',
            'Closed $from, reopened ${_hour(e.openedAt!)}', 'Coupée $from, rouverte ${_hour(e.openedAt!)}')
        : tr('خبر القطع $from، ولا خبر عن فتحها', 'Closed $from, no news of reopening',
            'Coupée $from, pas de réouverture annoncée');
    return RoadRow(
      mark: e.openedAt != null ? Mark.open : (recent ? Mark.closed : Mark.near),
      title: title,
      subtitle: state,
      onTap: e.title.isEmpty
          ? null
          : () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                isScrollControlled: true,
                backgroundColor: Sign.surface,
                builder: (_) => SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
                      Text(e.name, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Sign.text)),
                      Text(state, style: TextStyle(fontSize: 15, color: Sign.muted, height: 1.5)),
                      Text(e.title, style: TextStyle(fontSize: 16, height: 1.6, color: Sign.text)),
                    ]),
                  ),
                ),
              ),
    );
  }
}
