import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import '../core/models.dart';
import '../core/queue.dart';
import '../player/audio_handler.dart';
import 'dialogs.dart';
import '../l10n/strings.dart';

/// Starts playing a collection from [startId], then opens the player.
Future<void> playCollection(
  BuildContext context,
  WidgetRef ref,
  Collection collection,
  List<Item> items, {
  String? startId,
  bool shuffle = false,
}) async {
  final queue = buildQueue(items, startId: startId);
  if (queue.isEmpty) {
    showNotice(context, tr.nothingReady);
    return;
  }
  await _start(
    context,
    ref,
    queue,
    collection: collection,
    name: collection.name,
    private: collection.isPrivate,
    startId: startId,
    shuffle: shuffle,
  );
}

Future<void> _start(
  BuildContext context,
  WidgetRef ref,
  PlayQueue queue, {
  required Collection collection,
  required String name,
  required bool private,
  String? startId,
  bool shuffle = false,
}) async {
  final player = ref.read(playerProvider);

  if (shuffle) {
    await player.setMode(PlayMode.shuffle);
  } else if (player.mode == PlayMode.shuffle && startId != null) {
    // Tapping a specific video: play that one, then the rest in order.
    await player.setMode(PlayMode.continuous);
  }
  await player.playQueue(
    queue.items,
    startIndex: shuffle ? Random().nextInt(queue.items.length) : queue.startIndex,
    resolve: localSource(collection),
    collectionName: name,
    private: private,
  );
  if (context.mounted) context.push('/player');
}
