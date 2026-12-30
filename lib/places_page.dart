import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'places.dart';
import 'settings.dart';
import 'theme.dart';

IconData placeIcon(SavedPlace p) =>
    p.isHome ? Icons.home_outlined : p.isWork ? Icons.work_outline : Icons.place_outlined;

String wayName(SavedPlace from, SavedPlace to) =>
    tr('من «${from.label}» إلى «${to.label}»', '${from.label} to ${to.label}', '${from.label} à ${to.label}');

/// Men wein la wein: la2i7ten, w kel we7de fiya kel l 3anewin.
class WayPicker extends StatelessWidget {
  const WayPicker({super.key, required this.saved, required this.onChoose, required this.onHere, required this.onNew, required this.onSwap});
  final Saved saved;
  final void Function(End, String id) onChoose;
  final VoidCallback onHere, onSwap;
  final ValueChanged<End> onNew;

  static const _new = '+new', _here = '+here';

  Widget _menu(End end) {
    final now = end == End.from ? saved.from : saved.to;
    Widget row(IconData icon, String text, {bool strong = false}) => PointerInterceptor(
          child: Row(spacing: 12, children: [
            Icon(icon, size: 22, color: Sign.accent),
            Expanded(
                child: Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 17, fontWeight: strong ? FontWeight.w700 : FontWeight.w500, color: strong ? Sign.accent : Sign.text))),
          ]),
        );
    final label = end == End.from ? tr('من', 'From', 'De') : tr('إلى', 'To', 'À');
    return InputDecorator(
      isEmpty: now == null,
      decoration: InputDecoration(
        labelText: label,
        hintText: tr('اختر عنواناً', 'Choose an address', 'Choisir une adresse'),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        labelStyle: TextStyle(fontSize: 17, color: Sign.muted),
        hintStyle: TextStyle(fontSize: 17, color: Sign.muted),
        contentPadding: const EdgeInsetsDirectional.fromSTEB(14, 4, 8, 4),
        border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
        enabledBorder: OutlineInputBorder(
            borderRadius: const BorderRadius.all(Radius.circular(14)), borderSide: BorderSide(color: Sign.muted)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: ValueKey(end),
          isExpanded: true,
          value: now?.id,
          dropdownColor: Sign.surface,
          borderRadius: BorderRadius.circular(14),
          menuMaxHeight: 420,
          items: [
            for (final p in saved.places) DropdownMenuItem(value: p.id, child: row(placeIcon(p), p.label)),
            if (end == End.from)
              DropdownMenuItem(value: _here, child: row(Icons.my_location, tr('موقعي الآن', 'My location now', 'Ma position'))),
            DropdownMenuItem(value: _new, child: row(Icons.add, tr('عنوان جديد', 'New address', 'Nouvelle adresse'), strong: true)),
          ],
          onChanged: (id) {
            if (id == _new) return onNew(end);
            if (id == _here) return onHere();
            if (id != null) onChoose(end, id);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Column(spacing: 14, children: [_menu(End.from), _menu(End.to)])),
        IconButton(
          tooltip: tr('اعكس الطريق', 'Swap', 'Inverser'),
          color: Sign.accent,
          onPressed: saved.from == null && saved.to == null ? null : onSwap,
          icon: const Icon(Icons.swap_vert, size: 28),
        ),
      ]);
}

/// "عناويني": kel l 3anewin, w 7ad kel wa7ad 3adel w 7zof.
class PlacesPage extends StatelessWidget {
  const PlacesPage({super.key, required this.saved, required this.onAdd, required this.onMove, required this.onChange, required this.onUnwatch, this.alerts = false});
  final ValueNotifier<Saved> saved;
  final VoidCallback onAdd;
  final ValueChanged<SavedPlace> onMove;
  final ValueChanged<Saved> onChange;
  final ValueChanged<Way> onUnwatch;
  final bool alerts;

  void _remove(BuildContext context, SavedPlace p) {
    final before = saved.value;
    onChange(before.remove(p));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        persist: false,
        duration: const Duration(seconds: 6),
        content: Text(tr('حُذف «${p.label}»', '“${p.label}” deleted', '« ${p.label} » supprimé')),
        action: SnackBarAction(label: tr('تراجع', 'Undo', 'Annuler'), onPressed: () => onChange(before)),
      ));
  }

  Future<void> _edit(BuildContext context, SavedPlace p) async {
    final result = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Sign.surface,
      builder: (_) => PointerInterceptor(
          child: NameForm(
              title: tr('عدّل «${p.label}»', 'Edit “${p.label}”', 'Modifier « ${p.label} »'),
              name: p.label,
              canMove: true)),
    );
    if (result == NameForm.move) return onMove(p);
    if (result is String && result != p.label) onChange(saved.value.replace(p.edit(name: result)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Sign.surface,
        appBar: AppBar(
            backgroundColor: Sign.surface,
            title: Text(tr('عناويني', 'My addresses', 'Mes adresses'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ValueListenableBuilder(
              valueListenable: saved,
              builder: (context, now, _) => ListView(padding: const EdgeInsets.only(bottom: 24), children: [
                for (final p in now.places)
                  ListTile(
                    contentPadding: const EdgeInsetsDirectional.fromSTEB(20, 4, 8, 4),
                    leading: Icon(placeIcon(p), color: Sign.accent, size: 28),
                    title: Text(p.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Sign.text)),
                    onTap: () => _edit(context, p),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                          tooltip: tr('عدّل ${p.label}', 'Edit ${p.label}', 'Modifier ${p.label}'),
                          onPressed: () => _edit(context, p),
                          icon: Icon(Icons.edit_outlined, color: Sign.text)),
                      IconButton(
                          tooltip: tr('احذف ${p.label}', 'Delete ${p.label}', 'Supprimer ${p.label}'),
                          onPressed: () => _remove(context, p),
                          icon: Icon(Icons.delete_outline, color: Sign.red)),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
                  child: OutlinedButton.icon(
                      onPressed: onAdd,
                      icon: const Icon(Icons.add),
                      label: Text(tr('أضف عنواناً', 'Add an address', 'Ajouter une adresse'))),
                ),
                if (alerts && now.watched.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 4),
                    child: Text(tr('ننبّهك عن قطع هذه الطرقات', 'We alert you about these routes', 'Nous vous alertons pour ces trajets'),
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Sign.muted)),
                  ),
                  for (final w in now.watched)
                    ListTile(
                      contentPadding: const EdgeInsetsDirectional.fromSTEB(20, 0, 8, 0),
                      leading: Icon(Icons.notifications_active_outlined, color: Sign.accent),
                      title: Text(wayName(now.find(w.from)!, now.find(w.to)!),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Sign.text)),
                      trailing: IconButton(
                          tooltip: tr('أوقف التنبيه', 'Stop the alert', "Arrêter l'alerte"),
                          onPressed: () => onUnwatch(w),
                          icon: Icon(Icons.close, color: Sign.text)),
                    ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Text(tr('محفوظة على هاتفك فقط.', 'Saved on your phone only.', 'Enregistrées sur votre téléphone seulement.'),
                      style: TextStyle(fontSize: 14, color: Sign.muted)),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Byes2al 3an esem l 3enwen. Bi raje3 l esem, aw [move], aw null.
class NameForm extends StatefulWidget {
  const NameForm({super.key, required this.title, required this.name, this.canMove = false, this.ideas = const []});
  static const move = 0;
  final String title, name;
  final List<String> ideas;
  final bool canMove;

  @override
  State<NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<NameForm> {
  late final _text = TextEditingController(text: widget.name)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.name.length);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final name = _text.text.trim();
    if (name.isNotEmpty) Navigator.pop<Object>(context, name);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: [
            Text(widget.title,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.35, color: Sign.text)),
            TextField(
              controller: _text,
              maxLength: 30,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _done(),
              style: TextStyle(fontSize: 18, color: Sign.text),
              decoration: InputDecoration(
                  counterText: '',
                  labelText: tr('الاسم', 'Name', 'Nom'),
                  border: const OutlineInputBorder()),
            ),
            // Kabse we7de bala kteebe.
            if (widget.ideas.isNotEmpty)
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final idea in widget.ideas)
                  ActionChip(label: Text(idea), onPressed: () => Navigator.pop<Object>(context, idea)),
              ]),
            FilledButton(onPressed: _done, child: Text(tr('احفظ', 'Save', 'Enregistrer'))),
            if (widget.canMove)
              OutlinedButton.icon(
                  onPressed: () => Navigator.pop<Object>(context, NameForm.move),
                  icon: const Icon(Icons.edit_location_alt_outlined),
                  label: Text(tr('غيّر مكانه على الخريطة', 'Change its place on the map', 'Changer sa place sur la carte'))),
          ]),
        ),
      );
}
