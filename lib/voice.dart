/// L 7ake bel sawt, bel lebnene. Sawt l telephone fos7a, fa mnekteb l kelmet metel ma btenla2at.
library;

import 'drive.dart';

const _of = {3: 'تلات', 4: 'أربع', 5: 'خمس', 6: 'ست', 7: 'سبع', 8: 'تمن', 9: 'تسع', 10: 'عشر'};

String _some(int n, String one, String two, String many) => switch (n) {
      1 => one,
      2 => two,
      >= 3 && <= 10 => '${_of[n]} $many',
      _ => '$n ${one.replaceFirst(' وحدة', '')}',
    };

String _minutes(int n) => _some(n, 'دقيقة', 'دقيقتين', 'دقايق');
String _hours(int n) => _some(n, 'ساعة', 'ساعتين', 'ساعات');

String span(Duration d) {
  final m = d.inMinutes;
  if (m < 60) return _minutes(m < 1 ? 1 : m);
  final rest = m % 60;
  return '${_hours(m ~/ 60)}${rest == 0 ? '' : ' و${_minutes(rest)}'}';
}

String _list(Iterable<String> names) {
  final all = names.toSet().take(6).toList();
  return all.length < 2 ? all.join() : '${all.take(all.length - 1).join('، ')}، و${all.last}';
}

enum NewsState { fresh, loading, failed, offline, stale }

/// [route]: fi tari2 mbayyane. [on]: ma2tou3 3laya. [near]: 2arib menna. [closed]: kel Lebnen.
String lebanese({
  required NewsState state,
  required List<String> closed,
  bool route = false,
  List<String> on = const [],
  List<String> near = const [],
  Duration? checked,
  Duration? arrive,
}) {
  final ago = checked == null ? '' : checked.inMinutes < 1 ? 'فحصنا الأخبار هلق.' : 'آخر مرة فحصنا الأخبار من ${span(checked)}.';
  final old = switch (state) {
    NewsState.offline => 'ما في إنترنت، فهيدي آخر أخبار عنا، ويمكن تغيّرت.',
    NewsState.failed || NewsState.stale => 'ما قدرنا نجيب أخبار جديدة، فيمكن هيدي المعلومات قديمة.',
    _ => '',
  };
  if (state == NewsState.loading) return 'لحظة، عم نجيب الأخبار.';
  if (closed.isEmpty && state != NewsState.fresh) {
    return [
      state == NewsState.offline ? 'ما في إنترنت، وما منعرف وضع الطرقات هلق.' : 'ما قدرنا نجيب أخبار جديدة، وما منعرف وضع الطرقات هلق.',
      ago,
    ].where((s) => s.isNotEmpty).join(' ');
  }
  final count = _some(closed.toSet().length, 'طريق وحدة مقطوعة', 'طريقين مقطوعين', 'طرقات مقطوعة');
  return [
    if (route && on.isNotEmpty) 'انتبه! الطريق مقطوعة عند ${_list(on)}.'
    else if (route && near.isNotEmpty) 'انتبه، في قطع قريب من طريقك، عند ${_list(near)}.'
    else if (route) 'ما في خبر عن قطع على طريقك. بس هيدا ما بيعني إنها سالكة.'
    else if (closed.isEmpty) 'ما في خبر عن طرقات مقطوعة. بس هيدا ما بيعني إنو طريقك سالكة.'
    else 'في $count: ${_list(closed)}.',
    if (route && arrive != null) 'بدك تقريباً ${span(arrive)} لتوصل.',
    old,
    ago,
  ].where((s) => s.isNotEmpty).join(' ');
}

/// L leffet, metel ma bi2oula li 7addak bel siyara. [meters] null: hala2.
String lebaneseStep(Step s, int? meters) {
  if (s.turn == Turn.arrive) return meters == null ? 'وصلت. الحمدلله عالسلامة' : 'صرت قريب. بعد ${_meters(meters)} بتوصل';
  final on = s.street.isEmpty ? '' : ' عَ ${s.street}';
  final what = switch (s.turn) {
    Turn.right => 'لِفّ عاليمين$on',
    Turn.left => 'لِفّ عالشمال$on',
    Turn.slightRight => 'خِدّ يمينك$on',
    Turn.slightLeft => 'خِدّ شمالك$on',
    Turn.uturn => 'لِفّ وارجاع',
    Turn.roundabout => s.exit == 0 ? 'فوت عالدوّار' : 'عالدوّار، خود المخرج ${_exit[s.exit] ?? s.exit}$on',
    Turn.arrive => '',
  };
  return meters == null ? what : 'بعد ${_meters(meters)}، $what';
}

const _exit = {1: 'الأول', 2: 'التاني', 3: 'التالت', 4: 'الرابع', 5: 'الخامس'};

String _meters(int m) => m < 1000
    ? '$m متر'
    : switch (m / 1000) { 1 => 'كيلومتر', 1.5 => 'كيلومتر ونص', 2 => 'كيلومترين', final k => '${k == k.roundToDouble() ? k.toInt() : k} كيلومتر' };
