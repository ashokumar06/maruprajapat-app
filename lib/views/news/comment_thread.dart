import 'package:flutter/material.dart';
import '../../config/theme_config.dart';

/// Apply current blocks after pagination, since a block can finish mid-fetch.
void removeBlockedComments(List<dynamic> comments, bool Function(int) isBlocked) {
  comments.removeWhere((comment) {
    final id = int.tryParse(comment['author_id'].toString());
    return id != null && isBlocked(id);
  });
}

/// A comment placed in display order with its reply depth (0 or 1).
class ThreadedComment {
  final dynamic item;
  final int depth;
  const ThreadedComment(this.item, this.depth);
}

/// Orders comments so replies sit right under their parent (one level).
/// Replies whose parent is not in the list are shown top-level.
List<ThreadedComment> threadComments(List<dynamic> comments) {
  final ids = <int>{
    for (final c in comments)
      if (c['id'] is int) c['id'] as int,
  };
  final replies = <int, List<dynamic>>{};
  final roots = <dynamic>[];
  for (final c in comments) {
    final parentId = c['parent_comment_id'];
    if (parentId is int && parentId != c['id'] && ids.contains(parentId)) {
      replies.putIfAbsent(parentId, () => []).add(c);
    } else {
      roots.add(c);
    }
  }
  final result = <ThreadedComment>[];
  void addReplies(int id) {
    for (final r in replies[id] ?? const []) {
      result.add(ThreadedComment(r, 1));
      // Deeper replies flatten into the same indent level.
      if (r['id'] is int) addReplies(r['id'] as int);
    }
  }

  for (final root in roots) {
    result.add(ThreadedComment(root, 0));
    if (root['id'] is int) addReplies(root['id'] as int);
  }
  return result;
}

/// Ids of [commentId] and every reply below it.
Set<int> commentWithReplyIds(List<dynamic> comments, int commentId) {
  final out = <int>{commentId};
  var changed = true;
  while (changed) {
    changed = false;
    for (final c in comments) {
      final id = c['id'];
      if (id is int &&
          !out.contains(id) &&
          out.contains(c['parent_comment_id'])) {
        out.add(id);
        changed = true;
      }
    }
  }
  return out;
}

/// "Replying to X" chip with a cancel button.
class ReplyingToChip extends StatelessWidget {
  final String name;
  final VoidCallback? onCancel;
  const ReplyingToChip({super.key, required this.name, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: InputChip(
          label: Text(
            Localizations.localeOf(context).languageCode == 'en'
                ? 'Replying to $name'
                : '$name को जवाब',
            style: const TextStyle(fontSize: 12),
            overflow: TextOverflow.ellipsis,
          ),
          onDeleted: onCancel,
          deleteIcon: const Icon(Icons.close, size: 16),
          backgroundColor: ThemeConfig.surface,
        ),
      ),
    );
  }
}

class MissingReplyNotice extends StatelessWidget {
  final VoidCallback? onContinue;
  const MissingReplyNotice({super.key, required this.onContinue});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onContinue,
      child: Text(
        Localizations.localeOf(context).languageCode == 'en'
            ? 'Reply unavailable. Switch to a new comment'
            : 'जवाब देना संभव नहीं है। नई टिप्पणी लिखें',
      ),
    );
  }
}
