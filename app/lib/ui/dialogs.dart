import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../core/models.dart';
import '../l10n/strings.dart';

/// Asks for a text. Returns null if the user cancels or leaves it empty.
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String hint = '',
  String? action,
}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr.cancel)),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: Text(action ?? tr.ok),
        ),
      ],
    ),
  );
  final text = result?.trim();
  return text == null || text.isEmpty ? null : text;
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String? action,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr.cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(action ?? tr.delete)),
      ],
    ),
  );
  return result ?? false;
}

/// What [pickCollection] returns when its "Hidden side" row is tapped: the
/// hidden side still has to be opened, then one of its collections picked.
const faceBChoice = Collection(id: '', name: '', folder: '', createdAt: 0, updatedAt: 0);

/// What [pickCollection] returns when its "New playlist" row is
/// tapped: the collection still has to be created.
const newCollectionChoice = Collection(id: '+', name: '', folder: '', createdAt: 0, updatedAt: 0);

/// Asks to pick a collection among [collections]. With [faceBLine], a last
/// row that names none of them leads to the hidden playlists (see [faceBChoice]).
/// With [newLine], a first "New playlist" row (see
/// [newCollectionChoice]).
Future<Collection?> pickCollection(
  BuildContext context, {
  required String title,
  required List<Collection> collections,
  bool faceBLine = false,
  bool newLine = false,
}) =>
    showModalBottomSheet<Collection>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(title, style: Theme.of(context).textTheme.titleMedium),
            ),
            if (newLine)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(Icons.add_box_outlined),
                title: Text(tr.newCollection),
                onTap: () => Navigator.pop(context, newCollectionChoice),
              ),
            for (final collection in collections)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(Icons.library_music_outlined),
                title: Text(collection.name),
                onTap: () => Navigator.pop(context, collection),
              ),
            if (faceBLine)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(Icons.lock_outline, color: amber),
                title: Text(tr.faceB),
                subtitle: Text(tr.unlockHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, faceBChoice),
              ),
          ],
        ),
      ),
    );

enum DeleteCollectionChoice { move, deleteAll }

/// Deleting a collection that holds media: move them, or delete
/// everything. [message]: what leaves the phone and what stays on it (see
/// `deleteCollectionMessage`).
Future<DeleteCollectionChoice?> askDeleteCollection(
  BuildContext context, {
  required String name,
  required String message,
  required bool canMove,
}) =>
    showDialog<DeleteCollectionChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr.deleteNamed(name)),
        content: Text(message),
        actionsAlignment: MainAxisAlignment.end,
        actionsOverflowButtonSpacing: 4,
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr.cancel)),
          if (canMove)
            OutlinedButton(
              onPressed: () => Navigator.pop(context, DeleteCollectionChoice.move),
              child: Text(tr.moveVideosElsewhere),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context, DeleteCollectionChoice.deleteAll),
            child: Text(tr.deleteAll),
          ),
        ],
      ),
    );

void showNotice(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
