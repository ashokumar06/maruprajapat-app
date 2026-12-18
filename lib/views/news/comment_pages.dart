import '../../services/api_client.dart';

/// Offset pages can skip replies when a deletion shifts the next page.
/// Restart once, then let the view offer retry without replacing its list.
Future<List<dynamic>?> fetchCommentPages(
  int postId,
  String? viewerUid,
  bool Function() isCurrent,
) async {
  final dio = ApiClient().dio;
  for (var attempt = 0; attempt < 2; attempt++) {
    final comments = <dynamic>[];
    int? expected;
    for (var page = 1; ; page++) {
      final response = await dio.get(
        '/api/v1/posts/$postId/comments',
        options: ApiClient.forViewer(viewerUid),
        queryParameters: {'page': page, 'per_page': 50},
      );
      if (!isCurrent()) return null;
      final items = response.data?['items'] as List<dynamic>?;
      final total = response.data?['total'] as int?;
      final pages = response.data?['total_pages'] as int?;
      if (response.statusCode != 200 ||
          items == null ||
          total == null ||
          pages == null) {
        throw const FormatException('Invalid comments response');
      }
      expected ??= total;
      if (total != expected) break;
      comments.addAll(items);
      if (page >= pages) {
        if (comments.length == total) return comments;
        break;
      }
      if (items.isEmpty) break;
    }
  }
  throw const FormatException('Comments changed during pagination');
}
