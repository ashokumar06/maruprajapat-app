import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/theme_config.dart';

class InlineYoutubePlayer extends StatefulWidget {
  final String videoUrl;
  final double aspectRatio;
  final BorderRadius borderRadius;

  const InlineYoutubePlayer({
    super.key,
    required this.videoUrl,
    this.aspectRatio = 16 / 9,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
  });

  @override
  State<InlineYoutubePlayer> createState() => _InlineYoutubePlayerState();
}

class _InlineYoutubePlayerState extends State<InlineYoutubePlayer> {
  YoutubePlayerController? _controller;
  String? _videoId;

  @override
  void initState() {
    super.initState();
    _initializeController();
  }

  @override
  void didUpdateWidget(covariant InlineYoutubePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _controller?.close();
      _initializeController();
    }
  }

  void _initializeController() {
    _videoId = YoutubePlayerController.convertUrlToId(widget.videoUrl);
    if (_videoId == null || _videoId!.isEmpty) {
      _controller = null;
      return;
    }

    _controller = YoutubePlayerController(
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: true,
        mute: true,
        strictRelatedVideos: true,
        origin: 'https://www.youtube.com',
      ),
    );
    
    _controller!.loadVideoById(videoId: _videoId!);
  }

  @override
  void dispose() {
    _controller?.close();
    super.dispose();
  }

  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';

  Future<void> _openOnYouTube() async {
    final url = Uri.tryParse(widget.videoUrl.trim());
    try {
      if (url != null &&
          (url.scheme == 'http' || url.scheme == 'https') &&
          url.host.isNotEmpty &&
          await launchUrl(url, mode: LaunchMode.externalApplication)) {
        return;
      }
    } on PlatformException {
      // Some platforms throw instead of returning false.
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_isEnglish ? 'Could not open YouTube link' : 'YouTube लिंक नहीं खुल सका')),
    );
  }

  bool get _hasYouTubeLink {
    final uri = Uri.tryParse(widget.videoUrl.trim());
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return false;
    }
    return uri.host == 'youtu.be' ||
        uri.host == 'youtube.com' ||
        uri.host.endsWith('.youtube.com');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_controller == null)
          Container(
            constraints: const BoxConstraints(minHeight: 120),
            padding: const EdgeInsets.all(16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: widget.borderRadius,
            ),
            child: Text(
              _isEnglish
                  ? 'Video preview unavailable'
                  : 'वीडियो का पूर्वावलोकन उपलब्ध नहीं है',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
          )
        else
          ClipRRect(
            borderRadius: widget.borderRadius,
            child: YoutubePlayer(
              controller: _controller!,
              aspectRatio: widget.aspectRatio,
            ),
          ),
        if (_controller != null || _hasYouTubeLink) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _openOnYouTube,
              icon: const Icon(Icons.open_in_new, size: 16, color: ThemeConfig.primary),
              label: Text(
                _isEnglish ? 'Watch on YouTube' : 'YouTube पर देखें',
                style: const TextStyle(fontSize: 12, color: ThemeConfig.primary, fontWeight: FontWeight.bold),
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                backgroundColor: ThemeConfig.primary.withOpacity(0.1),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
