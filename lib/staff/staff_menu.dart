import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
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
                    leading: DishPhoto(
                      category: item.category,
                      imagePath: item.imagePath,
                    ),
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

  /// Shranjena fotografija jedi in nova, ki se naloži šele ob shranjevanju.
  late String? _imagePath = widget.item?.imagePath;
  Uint8List? _photo;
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

  /// Sistemski izbirnik fotografij; dovoljenj ne potrebuje. Fotografijo pomanjša,
  /// da je nalaganje hitro in datoteka majhna.
  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 80,
    );
    final photo = await picked?.readAsBytes();
    if (photo != null && mounted) setState(() => _photo = photo);
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    _run(
      () => repo.saveMenuItem(
        old: widget.item,
        name: _name.text.trim(),
        description: _description.text.trim(),
        category: _category,
        imagePath: _imagePath,
        photo: _photo,
      ),
    );
  }

  Future<void> _delete() async {
    final item = widget.item!;
    if (await confirm(context, 'Izbrišem jed ${item.name}?', 'Izbriši')) {
      _run(() => repo.deleteMenuItem(item));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = _photo != null || _imagePath != null;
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
            const SizedBox(height: 16),
            Row(
              children: [
                DishPhoto(
                  category: _category,
                  imagePath: _imagePath,
                  bytes: _photo,
                  size: 96,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: _busy ? null : _pickPhoto,
                        child: Text(
                          hasPhoto
                              ? 'Zamenjaj fotografijo'
                              : 'Dodaj fotografijo',
                        ),
                      ),
                      if (hasPhoto)
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                  _photo = null;
                                  _imagePath = null;
                                }),
                          child: const Text('Odstrani fotografijo'),
                        ),
                    ],
                  ),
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
