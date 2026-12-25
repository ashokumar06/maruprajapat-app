import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/news_provider.dart';
import '../../services/share_text.dart';
import '../../config/theme_config.dart';
import '../../models/post_model.dart';
import '../../services/api_client.dart';
import '../home/photo_url.dart';
import '../news/create_post_screen.dart';

class GalleryScreen extends StatelessWidget {
  const GalleryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = context.select((AuthProvider auth) => auth.firebaseUser?.uid);
    return _Gallery(key: ValueKey(uid), uid: uid);
  }
}

class _Gallery extends StatefulWidget {
  const _Gallery({required super.key, required this.uid});

  final String? uid;

  @override
  State<_Gallery> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<_Gallery> {
  static const int _perPage = 20;

  final List<PostModel> _items = [];
  int _page = 0;
  int _totalPages = 1;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  String? _error;
  int _requestId = 0;
  int _galleryRevision = 0;

  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;

  bool get _hasMore => _page < _totalPages;

  @override
  void initState() {
    super.initState();
    _load(refresh: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';

  Future<void> _load({bool refresh = false}) async {
    if (!refresh && (_isLoading || _isLoadingMore || !_hasMore)) return;
    final requestId = ++_requestId;
    final nextPage = refresh ? 1 : _page + 1;
    setState(() {
      if (refresh) {
        _isLoading = true;
        _error = null;
      } else {
        _isLoadingMore = true;
      }
    });
    try {
      final response = await ApiClient().dio.get(
        '/api/v1/posts/feed',
        options: ApiClient.forViewer(widget.uid),
        queryParameters: {
          'page': nextPage,
          'per_page': _perPage,
          'has_media': true,
        },
      );
      if (!mounted || requestId != _requestId) return;
      final data = response.data;
      if (data is! Map || data['items'] is! List) {
        throw const FormatException('Invalid feed response');
      }
      final photos = (data['items'] as List)
          .whereType<Map>()
          .map((e) => PostModel.fromJson(Map<String, dynamic>.from(e)))
          .where((p) => validatedPhotoUrl(p.mediaUrl) != null)
          .toList();
      setState(() {
        if (refresh) _items.clear();
        final seen = _items.map((p) => p.id).toSet();
        _items.addAll(photos.where((p) => seen.add(p.id)));
        _page = nextPage;
        _totalPages = (data['total_pages'] as num?)?.toInt() ?? nextPage;
      });
    } catch (e) {
      if (!mounted || requestId != _requestId) return;
      debugPrint('Gallery feed load failed: $e');
      if (refresh) {
        setState(() => _error = _isEnglish
            ? 'Could not load photos. Please try again.'
            : 'फ़ोटो लोड नहीं हो सकीं। कृपया फिर से कोशिश करें।');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEnglish
                ? 'Could not load more photos.'
                : 'और फ़ोटो लोड नहीं हो सकीं।'),
          ),
        );
      }
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  static bool _isVisible(NewsProvider news, PostModel post) =>
      !news.isDeleted(post.id) && !news.isBlocked(post.authorId);

  static final _whitespace = RegExp(r'\s+');

  String _searchText(String? value) =>
      (value ?? '').trim().toLowerCase().replaceAll(_whitespace, ' ');

  List<PostModel> get _filteredItems {
    final news = context.watch<NewsProvider>();
    final query = _searchText(_searchQuery);
    return _items.where((p) {
      if (!_isVisible(news, p)) return false;
      if (query.isEmpty) return true;
      return _searchText(p.textContent).contains(query) ||
          _searchText(p.authorName).contains(query) ||
          _searchText(p.communityName).contains(query);
    }).toList();
  }

  Future<void> _openCreatePost() async {
    final published = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (_) => const CreatePostScreen()),
    );
    if (!mounted || published != true) return;
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _isSearching = false;
      _galleryRevision++;
    });
    await _load(refresh: true);
  }

  String _caption(PostModel p) {
    final text = (p.textContent ?? '').trim();
    if (text.isNotEmpty) return text.split('\n').first;
    return p.communityName ?? (_isEnglish ? 'Community photo' : 'समाज फ़ोटो');
  }

  String _author(PostModel p) =>
      p.authorName ?? (_isEnglish ? 'Member' : 'सदस्य');

  String _date(PostModel p) {
    final d = p.createdAt?.toLocal();
    if (d == null) return '';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final title = _isEnglish ? 'Community Gallery' : 'समाज गैलरी (Gallery)';
    final headerHeight = MediaQuery.textScalerOf(context).scale(16) * 1.5 * (_isSearching ? 2 : 1) + 24;
    return Scaffold(
      backgroundColor: const Color(0xFFFAF8F5),
      appBar: AppBar(
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: _isSearching
            ? TextField(
                controller: _searchController,
                minLines: 1,
                maxLines: 2,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.search,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                autofocus: true,
                decoration: InputDecoration(
                  hintText: _isEnglish ? 'Search gallery...' : 'गैलरी में खोजें...',
                  border: InputBorder.none,
                  hintStyle: const TextStyle(color: ThemeConfig.textHint),
                ),
                style: const TextStyle(color: ThemeConfig.textPrimary, fontSize: 16, height: 1.5),
                onChanged: (val) => setState(() => _searchQuery = val),
              )
            : Tooltip(
                message: title,
                excludeFromSemantics: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: ThemeConfig.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    height: 1.5,
                  ),
                ),
              ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
        actions: [
          IconButton(
            tooltip: _isSearching
                ? (_isEnglish ? 'Close search' : 'खोज बंद करें')
                : (_isEnglish ? 'Search gallery' : 'गैलरी में खोजें'),
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _searchQuery = '';
                  _searchController.clear();
                }
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.add_photo_alternate_outlined),
            tooltip: _isEnglish ? 'Add photo post' : 'फ़ोटो पोस्ट जोड़ें',
            onPressed: _openCreatePost,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  String _emptyMessage() {
    if (_hasMore) {
      return _isEnglish
          ? 'No photos to show yet. Load more to continue.'
          : 'अभी दिखाने के लिए कोई फ़ोटो नहीं है। आगे देखने के लिए और फ़ोटो लोड करें।';
    }
    if (_searchQuery.trim().isNotEmpty) {
      return _isEnglish
          ? 'No photos match your search.'
          : 'आपकी खोज से मेल खाने वाली कोई फ़ोटो नहीं मिली।';
    }
    return _isEnglish ? 'No photos found' : 'कोई फोटो नहीं मिली';
  }

  Widget _buildEmptyMessage() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          _emptyMessage(),
          textAlign: TextAlign.center,
          style: const TextStyle(color: ThemeConfig.textSecondary),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 40, color: ThemeConfig.textHint),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: ThemeConfig.textSecondary)),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => _load(refresh: true),
                child: Text(_isEnglish ? 'Retry' : 'पुनः प्रयास करें'),
              ),
            ],
          ),
        ),
      );
    }
    final items = _filteredItems;
    return RefreshIndicator(
      onRefresh: () => _load(refresh: true),
      child: CustomScrollView(
        key: ValueKey(_galleryRevision),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_error != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    TextButton(
                      onPressed: () => _load(refresh: true),
                      child: Text(_isEnglish ? 'Retry' : 'पुनः प्रयास करें'),
                    ),
                  ],
                ),
              ),
            ),
          if (items.isEmpty)
            if (_hasMore)
              SliverToBoxAdapter(child: _buildEmptyMessage())
            else
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmptyMessage(),
              )
          else
            SliverPadding(
              padding: const EdgeInsets.all(12),
              sliver: SliverLayoutBuilder(
                builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
                  final width = constraints.crossAxisExtent;
                  final columns = width < 300 * scale ? 1 : 2;
                  final cardWidth = (width - (columns - 1) * 10) / columns;
                  final stackMetadata = columns == 1 || cardWidth < 150 * scale;
                  // Reserve scaled text lines plus padding below the photo.
                  final metadataHeight = 30 + (stackMetadata ? 64 : 50) * scale;
                  return SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      mainAxisExtent: cardWidth * 0.75 + metadataHeight,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _buildGalleryCard(items[index], stackMetadata),
                      childCount: items.length,
                    ),
                  );
                },
              ),
            ),
          if (_hasMore)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: Center(
                  child: _isLoadingMore
                      ? const CircularProgressIndicator(strokeWidth: 2)
                      : OutlinedButton(
                          onPressed: () => _load(),
                          child: Text(_isEnglish ? 'Load more' : 'और देखें'),
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGalleryCard(PostModel item, bool stackMetadata) {
    final community = item.communityName;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ThemeConfig.divider),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        onTap: () => _openFullScreenViewer(item),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                child: Hero(
                  tag: 'gallery_hero_${item.id}',
                  child: Image.network(
                    item.mediaUrl!.trim(),
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => const ContainerFallback(),
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
                    },
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (community != null && community.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: ThemeConfig.primary.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        community,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: ThemeConfig.primary,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    _caption(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: ThemeConfig.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Flex(
                    direction: stackMetadata ? Axis.vertical : Axis.horizontal,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        flex: stackMetadata ? 0 : 1,
                        fit: FlexFit.tight,
                        child: Text(
                          _author(item),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10, color: ThemeConfig.textSecondary),
                        ),
                      ),
                      if (_date(item).isNotEmpty) ...[
                        const SizedBox(width: 4),
                        Text(
                          _date(item),
                          style: const TextStyle(fontSize: 9, color: ThemeConfig.textHint),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openFullScreenViewer(PostModel item) {
    final uid = widget.uid;
    final url = item.mediaUrl!.trim();
    final title = _caption(item);
    final author = _author(item);
    final date = _date(item);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) {
          final english = Localizations.localeOf(context).languageCode == 'en';
          final viewer = context.select((AuthProvider auth) => auth.firebaseUser?.uid);
          if (viewer != uid ||
              !context.select<NewsProvider, bool>((news) => _isVisible(news, item))) {
            return Scaffold(
              appBar: AppBar(),
              body: Center(
                child: Text(english
                    ? 'This photo is no longer available.'
                    : 'यह फ़ोटो अब उपलब्ध नहीं है।'),
              ),
            );
          }
          final scaler = MediaQuery.textScalerOf(context);
          const lineHeight = 1.5;
          final headerHeight = (scaler.scale(15) + scaler.scale(11)) * lineHeight + 10;
          return Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
              iconTheme: const IconThemeData(color: Colors.white),
              title: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 15, height: lineHeight, fontWeight: FontWeight.bold),
                  ),
                  DefaultTextStyle.merge(
                    style: const TextStyle(color: Colors.white60, fontSize: 11, height: lineHeight),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    child: Row(
                      children: [
                        Flexible(child: Text(author)),
                        if (date.isNotEmpty)
                          Flexible(child: Text(' • $date')),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: english ? 'Share photo' : 'फ़ोटो शेयर करें',
                  icon: const Icon(Icons.share, color: Colors.white),
                  onPressed: () {
                    if (context.read<AuthProvider>().firebaseUser?.uid != uid) return;
                    shareText(context, 'Check out this photo: $url\nShared via Maru Prajapat App');
                  },
                ),
              ],
            ),
            body: Center(
              child: Hero(
                tag: 'gallery_hero_${item.id}',
                child: InteractiveViewer(
                  panEnabled: true,
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => const ContainerFallback(),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class ContainerFallback extends StatelessWidget {
  const ContainerFallback({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: ThemeConfig.background,
      child: const Center(
        child: Icon(
          Icons.image_not_supported_outlined,
          color: ThemeConfig.textHint,
          size: 32,
        ),
      ),
    );
  }
}
