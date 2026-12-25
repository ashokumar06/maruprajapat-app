import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/blood_request_provider.dart' show bloodGroups;
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../forms/form_validation.dart';
import 'blood_phone.dart';

class BloodDonor {
  final int id;
  final String? name;
  final String bloodGroup;
  final String district;
  final String? village;
  final String mobile;

  BloodDonor({
    required this.id,
    required this.name,
    required this.bloodGroup,
    required this.district,
    required this.village,
    required this.mobile,
  });

  factory BloodDonor.fromJson(Map<String, dynamic> json) => BloodDonor(
    id: json['id'] as int,
    name: json['name'] as String?,
    bloodGroup: json['blood_group'] as String,
    district: json['district'] as String,
    village: json['village'] as String?,
    mobile: json['mobile'] as String,
  );
}

/// Donor directory: own opt-in card + list of available donors with Call.
class BloodDonorsTab extends StatefulWidget {
  final Future<void> Function(String phone) onCall;

  final String uid;

  const BloodDonorsTab({super.key, required this.uid, required this.onCall});

  @override
  State<BloodDonorsTab> createState() => _BloodDonorsTabState();
}

typedef _DonorDetails = ({
  String? group,
  bool available,
  String district,
  String village,
  String mobile,
});

class _BloodDonorsTabState extends State<BloodDonorsTab>
    with AutomaticKeepAliveClientMixin<BloodDonorsTab> {
  final _districtCtrl = TextEditingController();
  final _villageCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _filterDistrictCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  String? _myGroup;
  String? _lastDonationDate;
  bool _available = true;
  bool get _isCurrent =>
      mounted && context.read<AuthProvider>().firebaseUser?.uid == widget.uid;

  bool _registered = false;
  bool _loadingMine = false;
  bool get _english => Localizations.localeOf(context).languageCode == 'en';

  String _text(String english, String hindi) => _english ? english : hindi;

  Object? _mineError;
  String get _mineErrorMessage => _mineError is DioException
      ? apiErrorText(_mineError!, isEnglish: _english)
      : _text(
          'Could not load donor profile.',
          'रक्तदाता प्रोफ़ाइल लोड नहीं हो सकी।',
        );
  bool _formOpen = false;
  bool _saving = false;
  late _DonorDetails _detailsBeforeEdit;

  String? _filterGroup;
  String _filterDistrict = '';
  final _donors = <int, BloodDonor>{};
  bool _loading = false;
  Object? _error;
  String get _errorMessage => _error is DioException
      ? apiErrorText(_error!, isEnglish: _english)
      : _text('Could not load donors.', 'रक्तदाता लोड नहीं हो सके।');
  bool _refreshFailed = false;
  int _page = 1;
  int _totalPages = 0;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    await Future.wait([
      _fetch(1, keepLoaded: true),
      if (!_formOpen && !_saving) _loadMine(),
    ]);
  }

  void _resetRegistration() {
    _registered = false;
    _myGroup = null;
    _lastDonationDate = null;
    _available = true;
    final profile = context.read<AuthProvider>().currentUserModel;
    final user = profile?.uid == widget.uid ? profile : null;
    _mobileCtrl.text = user?.contactNumber ?? '';
    _districtCtrl.text = user?.district ?? '';
    _villageCtrl.text = user?.village ?? '';
  }

  @override
  void dispose() {
    _districtCtrl.dispose();
    _villageCtrl.dispose();
    _mobileCtrl.dispose();
    _filterDistrictCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMine() async {
    if (_loadingMine) return;
    setState(() {
      _loadingMine = true;
      _mineError = null;
    });
    try {
      final res = await ApiClient().dio.get(
        '/api/v1/blood-donors/me',
        options: ApiClient.forUser(widget.uid).copyWith(
          validateStatus: (status) => status == 200 || status == 404,
        ),
      );
      if (!_isCurrent) return;
      if (res.statusCode == 404) {
        setState(_resetRegistration);
        return;
      }

      final data = res.data as Map;
      final group = data['blood_group'] as String;
      final district = data['district'] as String;
      final village = data['village'] as String?;
      final lastDonationDate = data['last_donation_date'] as String?;
      final mobile = data['mobile'] as String;
      final available = data['is_available'] as bool;
      setState(() {
        _registered = true;
        _myGroup = group;
        _lastDonationDate = lastDonationDate;
        _districtCtrl.text = district;
        _villageCtrl.text = village ?? '';
        _mobileCtrl.text = mobile;
        _available = available;
      });
    } catch (error) {
      if (!_isCurrent) return;
      setState(() {
        _mineError = error;
      });
    } finally {
      if (_isCurrent) setState(() => _loadingMine = false);
    }
  }

  Future<void> _fetch(int page, {bool keepLoaded = false}) async {
    final token = ++_token;
    setState(() {
      _loading = true;
      _error = null;
      _refreshFailed = false;
      if (page == 1 && !keepLoaded) {
        _donors.clear();
        _page = 1;
        _totalPages = 0;
      }
    });
    try {
      final res = await ApiClient().dio.get(
        '/api/v1/blood-donors',
        options: ApiClient.forUser(widget.uid),
        queryParameters: {
          'page': page,
          'per_page': 20,
          if (_filterGroup != null) 'blood_group': _filterGroup,
          if (_filterDistrict.isNotEmpty) 'district': _filterDistrict,
        },
      );
      if (token != _token || !_isCurrent) return;
      final data = res.data;
      if (res.statusCode != 200 || data is! Map || data['success'] != true) {
        throw const FormatException('Invalid donors response');
      }
      final rows = (data['items'] as List)
          .map((e) => BloodDonor.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      final totalPages = data['total_pages'] as int;
      setState(() {
        if (page == 1) _donors.clear();
        // New listings can shift a donor onto the next offset page.
        for (final donor in rows) {
          _donors[donor.id] = donor;
        }
        _page = page;
        _totalPages = totalPages;
      });
    } catch (error) {
      if (token != _token || !_isCurrent) return;
      setState(() {
        if (keepLoaded && _donors.isNotEmpty) {
          _refreshFailed =
              error is DioException &&
              const {
                DioExceptionType.connectionError,
                DioExceptionType.connectionTimeout,
                DioExceptionType.sendTimeout,
                DioExceptionType.receiveTimeout,
              }.contains(error.type);
          if (!_refreshFailed) _donors.clear();
        }
        _error = error;
      });
    } finally {
      if (token == _token && _isCurrent) setState(() => _loading = false);
    }
  }

  _DonorDetails get _currentDetails => (
    group: _myGroup,
    available: _available,
    district: _districtCtrl.text,
    village: _villageCtrl.text,
    mobile: _mobileCtrl.text,
  );

  void _openForm() {
    setState(() {
      _detailsBeforeEdit = _currentDetails;
      _formOpen = true;
    });
  }

  Future<void> _cancelEdit() async {
    if (_saving || !_formOpen) return;
    if (_currentDetails != _detailsBeforeEdit) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(_text('Discard changes?', 'बदलाव छोड़ें?')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_text('Keep editing', 'संपादन जारी रखें')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_text('Discard', 'छोड़ें')),
            ),
          ],
        ),
      );
      if (!_isCurrent || discard != true || _saving || !_formOpen) return;
    }
    setState(() {
      _myGroup = _detailsBeforeEdit.group;
      _available = _detailsBeforeEdit.available;
      _districtCtrl.text = _detailsBeforeEdit.district;
      _villageCtrl.text = _detailsBeforeEdit.village;
      _mobileCtrl.text = _detailsBeforeEdit.mobile;
      _formOpen = false;
    });
  }

  Future<void> _save() async {
    if (!_isCurrent ||
        _saving ||
        !validateAndRevealError(_formKey.currentState!) ||
        _myGroup == null) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ApiClient().dio.put(
        '/api/v1/blood-donors/me',
        options: ApiClient.forUser(widget.uid),
        data: {
          'blood_group': _myGroup,
          'district': _districtCtrl.text.trim(),
          'village': _villageCtrl.text.trim(),
          'mobile': normalizeBloodPhone(_mobileCtrl.text),
          'last_donation_date': _lastDonationDate,
          'is_available': _available,
        },
      );
      if (!_isCurrent) return;
      setState(() {
        _registered = true;
        _formOpen = false;
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _text('Donor details saved.', 'रक्तदाता जानकारी सहेजी गई।'),
          ),
        ),
      );
      await _fetch(1);
    } catch (error) {
      if (!_isCurrent) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is DioException
                ? apiErrorText(error, isEnglish: _english)
                : _text('Could not save details.', 'सहेजा नहीं जा सका।'),
          ),
        ),
      );
    } finally {
      if (_isCurrent) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_saving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(_text('Leave the donor list?', 'रक्तदाता सूची से हटें?')),
        content: Text(
          _text(
            'Your name and contact details will no longer appear on the list.',
            'आपका नाम और संपर्क विवरण सूची में नहीं दिखेंगे।',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_text('Cancel', 'रद्द करें')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              _text('Leave list', 'सूची से हटें'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (!_isCurrent || confirmed != true || _saving) return;
    setState(() => _saving = true);
    try {
      await ApiClient().dio.delete(
        '/api/v1/blood-donors/me',
        options: ApiClient.forUser(widget.uid),
      );
      if (!_isCurrent) return;
      setState(() {
        _formOpen = false;
        _resetRegistration();
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _text(
              'You have been removed from the donor list.',
              'आप रक्तदाता सूची से हटा दिए गए।',
            ),
          ),
        ),
      );
      await _fetch(1);
    } catch (error) {
      if (!_isCurrent) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is DioException
                ? apiErrorText(error, isEnglish: _english)
                : _text('Could not leave the list.', 'हटाया नहीं जा सका।'),
          ),
        ),
      );
    } finally {
      if (_isCurrent) setState(() => _saving = false);
    }
  }

  void _setFilterGroup(String? g) {
    if (g == _filterGroup) return;
    _filterGroup = g;
    _fetch(1);
  }

  void _searchDistrict() {
    final district = _filterDistrictCtrl.text.trim();
    if (district == _filterDistrict) return;
    _filterDistrict = district;
    _fetch(1);
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final content = RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
        children: [
          _buildMyCard(),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(_text('All', 'सभी')),
                    selected: _filterGroup == null,
                    onSelected: (_) => _setFilterGroup(null),
                  ),
                ),
                for (final g in bloodGroups)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(g),
                      selected: _filterGroup == g,
                      onSelected: (_) => _setFilterGroup(g),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _filterDistrictCtrl,
            minLines: 1,
            maxLines: 6,
            keyboardType: TextInputType.text,
            inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _searchDistrict(),
            decoration: InputDecoration(
              labelText: _text('Search by district', 'ज़िला से खोजें'),
              isDense: true,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _text('Search donors by district', 'ज़िले के अनुसार रक्तदाता खोजें'),
                icon: const Icon(Icons.search),
                onPressed: _searchDistrict,
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (_filterDistrict.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: InputChip(
                label: Text(
                  _text(
                    'District: $_filterDistrict',
                    'ज़िला: $_filterDistrict',
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                deleteButtonTooltipMessage: _text(
                  'Clear district filter',
                  'ज़िला फ़िल्टर हटाएँ',
                ),
                onDeleted: () {
                  if (_filterDistrictCtrl.text.trim() == _filterDistrict) {
                    _filterDistrictCtrl.clear();
                  }
                  _filterDistrict = '';
                  _fetch(1);
                },
              ),
            ),
          ..._buildList(),
        ],
      ),
    );
    return PopScope<Object?>(
      canPop: !_formOpen && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancelEdit();
      },
      child: content,
    );
  }

  List<Widget> _buildList() {
    if (_donors.isEmpty) {
      if (_loading) {
        return const [
          Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        ];
      }
      if (_error != null) {
        return [
          Center(child: Text(_errorMessage)),
          Center(
            child: TextButton(
              onPressed: () => _fetch(1),
              child: Text(_text('Retry', 'पुनः प्रयास करें')),
            ),
          ),
        ];
      }
      return [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Text(_text('No donors found.', 'कोई रक्तदाता नहीं मिला।')),
          ),
        ),
      ];
    }
    return [
      if (_refreshFailed)
        TextButton(
          onPressed: () => _fetch(1, keepLoaded: true),
          child: Text(
            _text(
              '$_errorMessage Showing previous list. Retry',
              '$_errorMessage पुरानी सूची दिख रही है। पुनः प्रयास करें',
            ),
          ),
        ),
      for (final d in _donors.values)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.red.shade50,
              child: Text(
                d.bloodGroup,
                style: TextStyle(
                  color: Colors.red.shade700,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(
              (d.name == null || d.name!.isEmpty)
                  ? _text('Blood donor', 'रक्तदाता')
                  : d.name!,
            ),
            subtitle: Text(
              [
                if (d.village != null && d.village!.isNotEmpty) d.village!,
                d.district,
              ].join(', '),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.phone, color: Colors.green),
              tooltip: _text('Call', 'कॉल करें'),
              onPressed: () => widget.onCall(d.mobile),
            ),
          ),
        ),
      if (_loading)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_error != null && !_refreshFailed)
        Center(
          child: TextButton(
            onPressed: () => _fetch(_page + 1),
            child: Text(
              _text(
                '$_errorMessage — Retry',
                '$_errorMessage — पुनः प्रयास करें',
              ),
            ),
          ),
        )
      else if (_error == null && _page < _totalPages)
        Center(
          child: TextButton(
            onPressed: () => _fetch(_page + 1),
            child: Text(_text('Show more', 'और देखें')),
          ),
        ),
    ];
  }

  Widget _profileCard({
    required Widget title,
    required Widget action,
    Widget? leading,
    Widget? subtitle,
  }) {
    return Card(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stack =
              constraints.maxWidth < 360 ||
              MediaQuery.textScalerOf(context).scale(14) > 18;
          final tile = ListTile(
            leading: leading,
            title: title,
            subtitle: subtitle,
            trailing: stack ? null : action,
          );
          if (!stack) return tile;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              tile,
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: action,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMyCard() {
    if (_loadingMine) {
      return Card(
        child: ListTile(
          title: Text(
            _text(
              'Loading donor profile…',
              'रक्तदाता प्रोफ़ाइल लोड हो रही है…',
            ),
          ),
        ),
      );
    }
    if (_mineError != null) {
      return _profileCard(
        title: Text(_mineErrorMessage),
        action: TextButton(
          onPressed: _loadMine,
          child: Text(_text('Retry', 'पुनः प्रयास करें')),
        ),
      );
    }
    if (!_formOpen) {
      return _profileCard(
        leading: const Icon(Icons.volunteer_activism, color: Colors.red),
        title: Text(
          _registered
              ? _text(
                  'You are a donor ($_myGroup)',
                  'आप रक्तदाता हैं ($_myGroup)',
                )
              : _text('Become a donor', 'रक्तदाता बनें'),
        ),
        subtitle: Text(
          _registered
              ? (_available
                    ? _text(
                        'Available — visible on the list',
                        'उपलब्ध — सूची में दिख रहे हैं',
                      )
                    : _text('Currently unavailable', 'अभी उपलब्ध नहीं'))
              : _text(
                  'Add your blood group so people can contact you when needed.',
                  'अपना ब्लड ग्रुप जोड़ें ताकि ज़रूरत में लोग संपर्क कर सकें',
                ),
        ),
        action: TextButton(
          onPressed: _saving ? null : _openForm,
          child: Text(
            _registered ? _text('Edit', 'बदलें') : _text('Join', 'जुड़ें'),
          ),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                isDense: false,
                itemHeight: null,
                initialValue: _myGroup,
                decoration: InputDecoration(
                  errorMaxLines: 12,
                  labelText: _text('Blood group', 'ब्लड ग्रुप'),
                ),
                items: [
                  for (final g in bloodGroups)
                    DropdownMenuItem(value: g, child: Text(g)),
                ],
                onChanged: _saving ? null : (v) => setState(() => _myGroup = v),
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: (v) => v == null
                    ? _text('Select a blood group', 'ब्लड ग्रुप चुनें')
                    : null,
              ),
              TextFormField(
                controller: _districtCtrl,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                enabled: !_saving,
                decoration: InputDecoration(
                  errorMaxLines: 12,
                  labelText: _text('District', 'ज़िला'),
                ),
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: (v) {
                  final length = v?.trim().runes.length ?? 0;
                  if (length < 2) return _text('Enter district', 'ज़िला लिखें');
                  return length > 255
                      ? _text('Maximum 255 characters', 'अधिकतम 255 अक्षर')
                      : null;
                },
              ),
              TextFormField(
                controller: _villageCtrl,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                enabled: !_saving,
                decoration: InputDecoration(
                  errorMaxLines: 12,
                  labelText: _text('Village (optional)', 'गाँव (वैकल्पिक)'),
                ),
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: (v) => (v?.trim().runes.length ?? 0) > 255
                    ? _text('Maximum 255 characters', 'अधिकतम 255 अक्षर')
                    : null,
              ),
              TextFormField(
                controller: _mobileCtrl,
                enabled: !_saving,
                keyboardType: TextInputType.phone,
                minLines: 1,
                maxLines: 6,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                decoration: InputDecoration(
                  errorMaxLines: 12,
                  labelText: _text('Mobile number', 'मोबाइल'),
                ),
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: (v) =>
                    isValidBloodPhone(v)
                    ? null
                    : _text(
                        'Enter a valid mobile number',
                        'सही मोबाइल नंबर लिखें',
                      ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _text('Available to donate now', 'अभी रक्तदान के लिए उपलब्ध'),
                ),
                value: _available,
                onChanged: _saving
                    ? null
                    : (v) => setState(() => _available = v),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  if (_registered)
                    TextButton(
                      onPressed: _saving ? null : _remove,
                      child: Text(
                        _text('Leave list', 'सूची से हटें'),
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  TextButton(
                    onPressed: _saving ? null : _cancelEdit,
                    child: Text(_text('Cancel', 'रद्द करें')),
                  ),
                  ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_text('Save', 'सहेजें')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
