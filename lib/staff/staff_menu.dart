import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../repository.dart';
import '../widgets.dart';

/// Urejanje menija: seznam jedi po kategorijah s stikalom »na voljo« (US-09, US-10, US-13).
class StaffMenu extends StatelessWidget {
  const StaffMenu({super.key});

  void _open(BuildContext context, [MenuItem? item]) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => DishForm(item: item)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Meni'),
        actions: const [LogoutButton()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(context),
        icon: const Icon(Icons.add),
        label: const Text('Dodaj jed'),
      ),
      body: Live<List<MenuItem>>(
        stream: repo.menu,
        builder: (context, items) => ListView(
          // Prostor, da gumb »Dodaj jed« ne prekrije zadnje jedi.
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            for (final category in categories.entries) ...[
              ListTile(
                title: Text(
                  category.value,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final item in items)
                if (item.category == category.key)
                  ListTile(
                    title: Text(item.name),
                    subtitle: Text(item.description),
                    onTap: () => _open(context, item),
                    trailing: Semantics(
                      label: 'Na voljo',
                      child: Switch(
                        value: item.available,
                        onChanged: (available) => attempt(
                          context,
                          () => repo.setAvailable(item.id, available),
                        ),
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Obrazec za novo jed ali urejanje obstoječe.
class DishForm extends StatefulWidget {
  const DishForm({super.key, this.item});

  /// Jed, ki jo urejamo; null pomeni novo jed.
  final MenuItem? item;

  @override
  State<DishForm> createState() => _DishFormState();
}

class _DishFormState extends State<DishForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name);
  late final _description = TextEditingController(
    text: widget.item?.description,
  );
  late String _category = widget.item?.category ?? categories.keys.first;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  /// Izvede shranjevanje ali brisanje in se ob uspehu vrne na seznam.
  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    final done = await attempt(context, action);
    if (!mounted) return;
    if (done) return Navigator.of(context).pop();
    setState(() => _busy = false);
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    _run(
      () => repo.saveMenuItem(
        id: widget.item?.id,
        name: _name.text.trim(),
        description: _description.text.trim(),
        category: _category,
      ),
    );
  }

  Future<void> _delete() async {
    final item = widget.item!;
    if (await confirm(context, 'Izbrišem jed ${item.name}?', 'Izbriši')) {
      _run(() => repo.deleteMenuItem(item.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.item == null ? 'Nova jed' : 'Urejanje jedi'),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              maxLength: 60,
              decoration: const InputDecoration(labelText: 'Ime'),
              validator: (value) =>
                  value!.trim().isEmpty ? 'Vnesi ime jedi' : null,
            ),
            TextFormField(
              controller: _description,
              maxLength: 200,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Opis'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in categories.entries)
                  ChoiceChip(
                    label: Text(category.value),
                    selected: _category == category.key,
                    onSelected: (_) => setState(() => _category = category.key),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (widget.item != null) ...[
                  TextButton(
                    onPressed: _busy ? null : _delete,
                    child: const Text('Izbriši'),
                  ),
                  const SizedBox(width: 8),
                ],
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: const Text('Shrani'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
