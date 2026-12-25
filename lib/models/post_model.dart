import 'package:flutter/widgets.dart' show StringCharacters;

class PostModel {
  static const titleLimit = 100;

  // Legacy text_content joins optional title and body with a blank line.
  // Only split when the first paragraph fits the composer's title field.
  ({String? title, String body}) get contentParts {
    final text = textContent ?? '';
    final split = text.indexOf('\n\n');
    if (split > 0) {
      final title = text.substring(0, split);
      final body = text.substring(split + 2);
      if (!title.contains(RegExp(r'[\r\n]')) &&
          title.trim().isNotEmpty &&
          title.characters.length <= titleLimit &&
          body.trim().isNotEmpty) {
        return (title: title, body: body);
      }
    }
    return (title: null, body: text);
  }

  final int id;
  final int authorId;
  final String? authorName;
  final String? authorPhoto;
  final String postType;
  final String? textContent;
  final String? mediaUrl;
  int likesCount;
  final int commentsCount;
  bool isLiked;
  final bool isDraft;
  final bool isVisible;
  final String? youtubeUrl;
  final bool isPinned;
  final String? locationName;
  final double? latitude;
  final double? longitude;
  final DateTime? createdAt;
  final List<String>? pollOptions;
  final Map<String, dynamic>? pollVotes;
  final int? communityId;
  final String? communityName;

  PostModel({
    required this.id,
    required this.authorId,
    this.authorName,
    this.authorPhoto,
    required this.postType,
    this.textContent,
    this.mediaUrl,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.isLiked = false,
    this.isDraft = false,
    this.isVisible = true,
    this.youtubeUrl,
    this.isPinned = false,
    this.locationName,
    this.latitude,
    this.longitude,
    this.createdAt,
    this.pollOptions,
    this.pollVotes,
    this.communityId,
    this.communityName,
  });

  factory PostModel.fromJson(Map<String, dynamic> json) {
    return PostModel(
      id: int.tryParse(json['id'].toString()) ?? 0,
      authorId: int.tryParse(json['author_id'].toString()) ?? 0,
      authorName: json['author_name']?.toString(),
      authorPhoto: json['author_photo']?.toString(),
      postType: json['post_type']?.toString() ?? 'text',
      textContent: json['text_content']?.toString(),
      mediaUrl: json['media_url']?.toString(),
      likesCount: int.tryParse(json['likes_count'].toString()) ?? 0,
      commentsCount: int.tryParse(json['comments_count'].toString()) ?? 0,
      isDraft: json['is_draft'] == true,
      isVisible: json['is_visible'] != false,
      youtubeUrl: json['youtube_url']?.toString(),
      isPinned: json['is_pinned'] == true,
      locationName: json['location_name']?.toString(),
      latitude: json['latitude'] != null
          ? double.tryParse(json['latitude'].toString())
          : null,
      longitude: json['longitude'] != null
          ? double.tryParse(json['longitude'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      pollOptions: json['poll_options'] != null
          ? List<String>.from(json['poll_options'].map((x) => x.toString()))
          : null,
      pollVotes: json['poll_votes'] != null
          ? Map<String, dynamic>.from(json['poll_votes'])
          : null,
      communityId: json['community_id'] != null
          ? int.tryParse(json['community_id'].toString())
          : null,
      communityName: json['community_name']?.toString(),
      isLiked: json['is_liked'] == true,
    );
  }

  PostModel withCommentCount(int count) => PostModel.fromJson({
    ...toJson(),
    'comments_count': count < 0 ? 0 : count,
  });

  PostModel withPollResults(PostModel result) => PostModel.fromJson({
    ...toJson(),
    'poll_options': result.pollOptions,
    'poll_votes': result.pollVotes,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'author_id': authorId,
      'author_name': authorName,
      'author_photo': authorPhoto,
      'post_type': postType,
      'text_content': textContent,
      'media_url': mediaUrl,
      'likes_count': likesCount,
      'comments_count': commentsCount,
      'is_draft': isDraft,
      'is_visible': isVisible,
      'youtube_url': youtubeUrl,
      'is_pinned': isPinned,
      'location_name': locationName,
      'latitude': latitude,
      'longitude': longitude,
      'created_at': createdAt?.toIso8601String(),
      'poll_options': pollOptions,
      'poll_votes': pollVotes,
      'community_id': communityId,
      'community_name': communityName,
      'is_liked': isLiked,
    };
  }
}
