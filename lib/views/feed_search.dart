import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_client.dart';
import '../services/api_error.dart';

// Keep a little context before late matches without splitting Hindi clusters.
String searchPreview(String text, String query) {
  final match = RegExp(
    RegExp.escape(query),
    caseSensitive: false,
    unicode: true,
  ).firstMatch(text);
  if (match == null) return text;

  final clusters = text.characters.iterator;
  var offset = 0;
  var count = 0;
  while (offset < match.start && clusters.moveNext()) {
    offset += clusters.current.length;
    if (offset <= match.start) count++;
  }
  final snippet = count > 10 ? '…${text.characters.skip(count - 10)}' : text;
  return snippet.replaceAll(RegExp(r'\s+'), ' ');
}

class FeedSearch extends StatefulWidget {
  const FeedSearch({
    super.key,
    required this.path,
    required this.hint,
    required this.itemBuilder,
    this.category,
    this.isVisible,
  });
  final String path;
  final String hint;
  final String? category;
  final bool Function(BuildContext, Map<String, dynamic>)? isVisible;
  final Widget Function(BuildContext, Map<String, dynamic>, String)
      itemBuilder;

  @override
  State<FeedSearch> createState() => _FeedSearchState();
}

class _FeedSearchState extends State<FeedSearch> {
  final _controller = TextEditingController();
  final _searchFocus = FocusNode();
  final _items = <int, Map<String, dynamic>>{};
  Timer? _timer;
  String _query = '';
  // API counts Unicode code points. TextField.maxLength counts graphemes.
  bool get _tooLong => _query.runes.length > 100;
  int _generation = 0;
  int _page = 0;
  bool _busy = false, _more = false;
  ({String en, String hi})? _error;

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _change(String value) {
    _timer?.cancel();
    _generation++;
    setState(() {
      _query = value.trim();
      _items.clear();
      _page = 0;
      _error = null;
      _more = false;
      _busy = _query.isNotEmpty && !_tooLong;
    });
    if (_busy) _timer = Timer(const Duration(milliseconds: 350), _load);
  }

  Future<void> _load() async {
    if (_tooLong || _query.isEmpty) return;
    final generation = _generation;
    final page = _page + 1;
    setState(() => _busy = true);
    try {
      final response = await ApiClient().dio.get<Map<String, dynamic>>(
        widget.path,
        queryParameters: {
          'q': _query,
          'page': page,
          if (widget.category != null) 'category': widget.category,
        },
      );
      if (!mounted || generation != _generation) return;
      final data = response.data!;
      final rows = (data['items'] as List).cast<Map<String, dynamic>>();
      final more = page < (data['total_pages'] as int);
      setState(() {
        for (final row in rows) {
          _items[row['id'] as int] = row;
        }
        _page = page;
        _more = more;
        _error = null;
        _busy = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = (en: apiErrorText(e, isEnglish: true), hi: apiErrorText(e));
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final en = Localizations.localeOf(context).languageCode == 'en';
    final rows = _items.values
        .where((row) => widget.isVisible?.call(context, row) ?? true)
        .toList();
    return Scaffold(
      appBar: AppBar(
        // Reserve two scaled lines plus field padding and focused border.
        toolbarHeight: math.max(
          kToolbarHeight,
          MediaQuery.textScalerOf(context).scale(16) * 3.2 + 32,
        ),
        title: TextField(
          controller: _controller,
          focusNode: _searchFocus,
          autofocus: true,
          minLines: 1,
          maxLines: 2,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          onChanged: _change,
          decoration: InputDecoration(
            hintText: widget.hint,
            suffixIcon: IconButton(
              icon: const Icon(Icons.clear),
              tooltip: MaterialLocalizations.of(context).clearButtonTooltip,
              onPressed: () {
                _controller.clear();
                _change('');
                _searchFocus.requestFocus();
              },
            ),
          ),
        ),
      ),
      body: ListView.builder(
        key: ValueKey(_generation),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: rows.length + 1,
        itemBuilder: (context, index) {
          if (index < rows.length)
            return widget.itemBuilder(context, rows[index], _query);
          if (_tooLong) {
            return ListTile(
              title: Text(
                en ? 'Shorten your search' : 'खोज के लिए कम अक्षर लिखें',
              ),
            );
          }
          if (_busy) return const LinearProgressIndicator();
          final error = _error;
          if (error != null || _more) {
            return Column(
              children: [
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(en ? error.en : error.hi, textAlign: TextAlign.center),
                  ),
                TextButton(
                  onPressed: _load,
                  child: Text(
                    error != null
                        ? (en ? 'Retry' : 'फिर कोशिश करें')
                        : (en ? 'Load more' : 'और देखें'),
                  ),
                ),
              ],
            );
          }
          if (rows.isEmpty && _query.isNotEmpty) {
            return Center(
              child: Text(en ? 'No results' : 'कोई परिणाम नहीं मिला'),
            );
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }
}

class SearchButton extends StatelessWidget {
  const SearchButton({super.key, required this.search});
  final FeedSearch search;
  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.search),
    tooltip: search.hint,
    onPressed: () => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) {
          final uid = context.watch<AuthProvider>().firebaseUser?.uid;
          return KeyedSubtree(key: ValueKey(uid), child: search);
        },
      ),
    ),
  );
}
