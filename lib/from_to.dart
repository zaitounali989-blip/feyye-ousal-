import 'package:flutter/material.dart';

import 'places.dart';
import 'search.dart';
import 'settings.dart';
import 'theme.dart';
import 'trip.dart';

/// Fo2 l map: "men" w "ila". Kabse 3a wa7de btenzal la2i7et l 3anewin.
class FromToBar extends StatelessWidget {
  const FromToBar({super.key, required this.from, required this.to, required this.open, required this.busy, required this.onOpen, required this.onSwap, required this.onClear});
  final Address? from, to;
  final End? open;
  final bool busy;
  final ValueChanged<End> onOpen;
  final VoidCallback onSwap;
  final VoidCallback? onClear;

  Widget _row(End end) {
    final now = end == End.from ? from : to;
    final on = open == end;
    return Semantics(
      button: true,
      expanded: on,
      child: InkWell(
        key: ValueKey(end),
        onTap: () => onOpen(end),
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          color: on ? Sign.accent.withValues(alpha: .1) : null,
          padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 6, 6),
          child: Row(children: [
            SizedBox(
                width: 42,
                child: Text(end == End.from ? tr('من', 'From', 'De') : tr('إلى', 'To', 'À'),
                    style: TextStyle(fontSize: 15, color: Sign.muted))),
            Expanded(
              child: Text(now?.label ?? tr('اختر العنوان', 'Choose an address', 'Choisir une adresse'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 17,
                      fontWeight: now == null ? FontWeight.w500 : FontWeight.w600,
                      color: now == null ? Sign.accent : Sign.text)),
            ),
            Icon(on ? Icons.expand_less : Icons.expand_more, color: Sign.muted),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Material(
        elevation: 6,
        color: Sign.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
              child: Column(children: [
                _row(End.from),
                Divider(height: 1, color: Sign.line, indent: 18),
                _row(End.to),
              ]),
            ),
            Column(children: [
              if (onClear != null)
                IconButton(
                    tooltip: tr('امسح الطريق', 'Clear the route', "Effacer l'itinéraire"),
                    color: Sign.muted,
                    onPressed: onClear,
                    icon: const Icon(Icons.close)),
              IconButton(
                  tooltip: tr('اعكس الطريق', 'Swap', 'Inverser'),
                  color: Sign.accent,
                  onPressed: onSwap,
                  icon: const Icon(Icons.swap_vert, size: 28)),
            ]),
          ]),
          if (busy) const LinearProgressIndicator(minHeight: 3),
        ]),
      );
}

/// L la2i7a li btenzal: mawke3e, no2ta 3al map, ekher 3anewin, w ba7es.
class AddressList extends StatelessWidget {
  const AddressList({super.key, required this.end, required this.saved, required this.near, required this.onPick, required this.onMap, required this.onRemove});
  final End end;
  final Saved saved;
  final Spot? Function() near;
  final ValueChanged<Address> onPick;
  final VoidCallback onMap;
  final ValueChanged<Address> onRemove;

  Widget _row(IconData icon, String text, VoidCallback onTap, {Widget? trailing}) => InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 16),
            child: Row(children: [
              Icon(icon, color: Sign.accent),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Sign.text))),
              trailing ?? const SizedBox(width: 16),
            ]),
          ),
        ),
      );

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
        child: Text(text, style: TextStyle(fontSize: 14, color: Sign.muted)),
      );

  @override
  Widget build(BuildContext context) {
    final names = {for (final p in saved.places) p.label};
    return PlaceSearch(
      hint: tr('اكتب اسم المكان أو الشارع', 'Type a place or street', 'Tapez un lieu ou une rue'),
      near: near,
      onPick: (p) => onPick(Address(id: '${DateTime.now().microsecondsSinceEpoch}', name: p.name, spot: p.spot)),
      idle: [
        _row(Icons.my_location, Address.here.label, () => onPick(Address.here)),
        _row(Icons.touch_app_outlined, tr('اختر من الخريطة', 'Choose on the map', 'Choisir sur la carte'), onMap),
        if (saved.places.isNotEmpty) _title(tr('آخر العناوين', 'Recent addresses', 'Adresses récentes')),
        for (final p in saved.places)
          _row(Icons.history, p.label, () => onPick(p),
              trailing: saved.inUse(p)
                  ? null
                  : IconButton(
                      tooltip: tr('احذف ${p.label}', 'Delete ${p.label}', 'Supprimer ${p.label}'),
                      color: Sign.muted,
                      onPressed: () => onRemove(p),
                      icon: const Icon(Icons.close, size: 20))),
        _title(tr('أماكن معروفة', 'Well-known places', 'Lieux connus')),
        for (final p in knownAddresses)
          if (!names.contains(p.label)) _row(Icons.place_outlined, p.label, () => onPick(p)),
        const SizedBox(height: 8),
      ],
    );
  }
}
