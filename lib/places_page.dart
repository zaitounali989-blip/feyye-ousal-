import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'places.dart';
import 'settings.dart';
import 'theme.dart';

IconData kindIcon(Kind k) => k == Kind.home ? Icons.home_outlined : Icons.work_outline;

/// "أماكني": kel l byout w l marakez, w 7ad kel wa7ad 3adel w 7zof.
class PlacesPage extends StatelessWidget {
  const PlacesPage({super.key, required this.saved, required this.onAdd, required this.onMove, required this.onChange});
  final ValueNotifier<Saved> saved;
  final ValueChanged<Kind> onAdd;
  final ValueChanged<SavedPlace> onMove;
  final ValueChanged<Saved> onChange;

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
            title: Text(tr('أماكني', 'My places', 'Mes lieux'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ValueListenableBuilder(
              valueListenable: saved,
              builder: (context, now, _) => ListView(padding: const EdgeInsets.only(bottom: 24), children: [
                for (final k in Kind.values) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                    child: Text(k == Kind.home ? tr('البيوت', 'Homes', 'Maisons') : tr('أماكن العمل', 'Workplaces', 'Lieux de travail'),
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Sign.muted)),
                  ),
                  for (final p in now.of(k))
                    ListTile(
                      contentPadding: const EdgeInsetsDirectional.fromSTEB(20, 4, 8, 4),
                      leading: Icon(kindIcon(k), color: Sign.accent, size: 28),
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
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
                    child: OutlinedButton.icon(
                      onPressed: () => onAdd(k),
                      icon: const Icon(Icons.add),
                      label: Text(k == Kind.home
                          ? now.of(k).isEmpty ? tr('أضف بيتك', 'Add your home', 'Ajouter votre maison') : tr('أضف بيتاً آخر', 'Add another home', 'Ajouter une autre maison')
                          : now.of(k).isEmpty ? tr('أضف مكان عملك', 'Add your workplace', 'Ajouter votre travail') : tr('أضف مكان عمل آخر', 'Add another workplace', 'Ajouter un autre lieu de travail')),
                    ),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Text(tr('محفوظة على هاتفك فقط.', 'Saved on your phone only.', 'Enregistrés sur votre téléphone seulement.'),
                      style: TextStyle(fontSize: 14, color: Sign.muted)),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Byes2al 3an esem l matra7. Bi raje3 l esem, aw [move], aw null.
class NameForm extends StatefulWidget {
  const NameForm({super.key, required this.title, required this.name, this.canMove = false});
  static const move = 0;
  final String title, name;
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
              autofocus: !widget.canMove,
              maxLength: 30,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _done(),
              style: TextStyle(fontSize: 18, color: Sign.text),
              decoration: InputDecoration(
                  counterText: '',
                  labelText: tr('الاسم', 'Name', 'Nom'),
                  border: const OutlineInputBorder()),
            ),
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
