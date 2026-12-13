import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/blood_request_provider.dart' show bloodGroups;
import '../../services/api_client.dart';
import '../../services/api_error.dart';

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

  const BloodDonorsTab({super.key, required this.onCall});

  @override
  State<BloodDonorsTab> createState() => _BloodDonorsTabState();
}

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
  bool _registered = false;
  bool _loadingMine = false;
  String? _mineError;
  bool _formOpen = false;
  bool _saving = false;
  late ({
    String? group,
    bool available,
    String district,
    String village,
    String mobile,
  }) _detailsBeforeEdit;

  String? _filterGroup;
  String _filterDistrict = '';
  final _donors = <int, BloodDonor>{};
  bool _loading = false;
  String? _error;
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
    final user = context.read<AuthProvider>().currentUserModel;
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
        options: Options(
          validateStatus: (status) => status == 200 || status == 404,
        ),
      );
      if (!mounted) return;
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
      if (!mounted) return;
      setState(() {
        _mineError = error is DioException
            ? apiErrorText(error)
            : 'रक्तदाता प्रोफ़ाइल लोड नहीं हो सकी।';
      });
    } finally {
      if (mounted) setState(() => _loadingMine = false);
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
        queryParameters: {
          'page': page,
          'per_page': 20,
          if (_filterGroup != null) 'blood_group': _filterGroup,
          if (_filterDistrict.isNotEmpty) 'district': _filterDistrict,
        },
      );
      if (token != _token || !mounted) return;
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
      if (token != _token || !mounted) return;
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
        _error = error is DioException
            ? apiErrorText(error)
            : 'रक्तदाता लोड नहीं हो सके।';
      });
    } finally {
      if (token == _token && mounted) setState(() => _loading = false);
    }
  }

  void _openForm() {
    setState(() {
      _detailsBeforeEdit = (
        group: _myGroup,
        available: _available,
        district: _districtCtrl.text,
        village: _villageCtrl.text,
        mobile: _mobileCtrl.text,
      );
      _formOpen = true;
    });
  }

  void _cancelEdit() {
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
    if (_saving || !_formKey.currentState!.validate() || _myGroup == null) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ApiClient().dio.put(
        '/api/v1/blood-donors/me',
        data: {
          'blood_group': _myGroup,
          'district': _districtCtrl.text.trim(),
          'village': _villageCtrl.text.trim(),
          'mobile': _mobileCtrl.text.trim(),
          'last_donation_date': _lastDonationDate,
          'is_available': _available,
        },
      );
      if (!mounted) return;
      setState(() {
        _registered = true;
        _formOpen = false;
      });
      messenger.showSnackBar(
        const SnackBar(content: Text('रक्तदाता जानकारी सहेजी गई।')),
      );
      await _fetch(1);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is DioException ? apiErrorText(error) : 'सहेजा नहीं जा सका।',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _remove() async {
    if (_saving) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('रक्तदाता सूची से हटें?'),
        content: const Text('आपका नाम और संपर्क विवरण सूची में नहीं दिखेंगे।'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('रद्द करें'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('सूची से हटें', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _saving) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      await ApiClient().dio.delete('/api/v1/blood-donors/me');
      if (!mounted) return;
      setState(() {
        _formOpen = false;
        _resetRegistration();
      });
      messenger.showSnackBar(
        const SnackBar(content: Text('आप रक्तदाता सूची से हटा दिए गए।')),
      );
      await _fetch(1);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is DioException ? apiErrorText(error) : 'हटाया नहीं जा सका।',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _setFilterGroup(String? g) {
    _filterGroup = g;
    _fetch(1);
  }

  void _searchDistrict() {
    _filterDistrict = _filterDistrictCtrl.text.trim();
    _fetch(1);
  }

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
        children: [
          _buildMyCard(),
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('सभी'),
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
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _searchDistrict(),
            decoration: InputDecoration(
              labelText: 'ज़िला से खोजें',
              isDense: true,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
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
                  'ज़िला: $_filterDistrict',
                  overflow: TextOverflow.ellipsis,
                ),
                deleteButtonTooltipMessage: 'ज़िला फ़िल्टर हटाएँ',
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
          Center(child: Text(_error!)),
          Center(
            child: TextButton(
              onPressed: () => _fetch(1),
              child: const Text('पुनः प्रयास करें'),
            ),
          ),
        ];
      }
      return const [
        Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: Text('कोई रक्तदाता नहीं मिला।')),
        ),
      ];
    }
    return [
      if (_refreshFailed)
        TextButton(
          onPressed: () => _fetch(1, keepLoaded: true),
          child: Text('$_error पुरानी सूची दिख रही है। पुनः प्रयास करें'),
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
              (d.name == null || d.name!.isEmpty) ? 'रक्तदाता' : d.name!,
            ),
            subtitle: Text(
              [
                if (d.village != null && d.village!.isNotEmpty) d.village!,
                d.district,
              ].join(', '),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.phone, color: Colors.green),
              tooltip: 'कॉल करें',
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
            child: Text('$_error — पुनः प्रयास करें'),
          ),
        )
      else if (_error == null && _page < _totalPages)
        Center(
          child: TextButton(
            onPressed: () => _fetch(_page + 1),
            child: const Text('और देखें'),
          ),
        ),
    ];
  }

  Widget _buildMyCard() {
    if (_loadingMine) {
      return const Card(
        child: ListTile(title: Text('रक्तदाता प्रोफ़ाइल लोड हो रही है…')),
      );
    }
    if (_mineError != null) {
      return Card(
        child: ListTile(
          title: Text(_mineError!),
          trailing: TextButton(
            onPressed: _loadMine,
            child: const Text('पुनः प्रयास करें'),
          ),
        ),
      );
    }
    if (!_formOpen) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.volunteer_activism, color: Colors.red),
          title: Text(
            _registered ? 'आप रक्तदाता हैं ($_myGroup)' : 'रक्तदाता बनें',
          ),
          subtitle: Text(
            _registered
                ? (_available
                      ? 'उपलब्ध — सूची में दिख रहे हैं'
                      : 'अभी उपलब्ध नहीं')
                : 'अपना ब्लड ग्रुप जोड़ें ताकि ज़रूरत में लोग संपर्क कर सकें',
          ),
          trailing: TextButton(
            onPressed: _saving ? null : _openForm,
            child: Text(_registered ? 'बदलें' : 'जुड़ें'),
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
                initialValue: _myGroup,
                decoration: const InputDecoration(labelText: 'ब्लड ग्रुप'),
                items: [
                  for (final g in bloodGroups)
                    DropdownMenuItem(value: g, child: Text(g)),
                ],
                onChanged: _saving ? null : (v) => setState(() => _myGroup = v),
                validator: (v) => v == null ? 'ब्लड ग्रुप चुनें' : null,
              ),
              TextFormField(
                controller: _districtCtrl,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'ज़िला'),
                validator: (v) {
                  final length = v?.trim().runes.length ?? 0;
                  if (length < 2) return 'ज़िला लिखें';
                  return length > 255 ? 'अधिकतम 255 अक्षर' : null;
                },
              ),
              TextFormField(
                controller: _villageCtrl,
                enabled: !_saving,
                decoration: const InputDecoration(labelText: 'गाँव (वैकल्पिक)'),
                validator: (v) => (v?.trim().runes.length ?? 0) > 255
                    ? 'अधिकतम 255 अक्षर'
                    : null,
              ),
              TextFormField(
                controller: _mobileCtrl,
                enabled: !_saving,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'मोबाइल'),
                validator: (v) =>
                    RegExp(r'^\+?[0-9]{10,15}$').hasMatch((v ?? '').trim())
                    ? null
                    : 'सही मोबाइल नंबर लिखें',
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('अभी रक्तदान के लिए उपलब्ध'),
                value: _available,
                onChanged: _saving ? null : (v) => setState(() => _available = v),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  if (_registered)
                    TextButton(
                      onPressed: _saving ? null : _remove,
                      child: const Text(
                        'सूची से हटें',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  TextButton(
                    onPressed: _saving ? null : _cancelEdit,
                    child: const Text('रद्द करें'),
                  ),
                  ElevatedButton(
                    onPressed: _saving ? null : _save,
                    child: const Text('सहेजें'),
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
