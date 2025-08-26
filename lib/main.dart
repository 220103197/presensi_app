import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PresensiApp());
}

class PresensiApp extends StatelessWidget {
  const PresensiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Presensi Sederhana',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
      ),
      home: const Bootstrapper(),
    );
  }
}

/// Memastikan user sudah isi nama sekali (disimpan di SharedPreferences)
class Bootstrapper extends StatefulWidget {
  const Bootstrapper({super.key});
  @override
  State<Bootstrapper> createState() => _BootstrapperState();
}

class _BootstrapperState extends State<Bootstrapper> {
  String? _displayName;

  @override
  void initState() {
    super.initState();
    _loadName();
  }

  Future<void> _loadName() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _displayName = prefs.getString('display_name');
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_displayName == null) {
      return NameSetupScreen(onSaved: (name) async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('display_name', name);
        setState(() => _displayName = name);
      });
    }
    return HomeScreen(displayName: _displayName!);
  }
}

/// Halaman pengisian nama
class NameSetupScreen extends StatefulWidget {
  final ValueChanged<String> onSaved;
  const NameSetupScreen({super.key, required this.onSaved});

  @override
  State<NameSetupScreen> createState() => _NameSetupScreenState();
}

class _NameSetupScreenState extends State<NameSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Set Nama')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              const Text(
                'Masukkan nama yang akan ditampilkan pada presensi.',
                style: TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _controller,
                decoration: const InputDecoration(
                  labelText: 'Nama lengkap',
                  border: OutlineInputBorder(),
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Nama tidak boleh kosong'
                    : null,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () {
                  if (_formKey.currentState!.validate()) {
                    widget.onSaved(_controller.text.trim());
                  }
                },
                icon: const Icon(Icons.save),
                label: const Text('Simpan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Model data presensi per hari
class AttendanceRecord {
  final String dateKey; // format: yyyy-MM-dd (tanggal lokal)
  final DateTime? checkIn;
  final DateTime? checkOut;

  AttendanceRecord({
    required this.dateKey,
    this.checkIn,
    this.checkOut,
  });

  Duration get duration {
    if (checkIn != null && checkOut != null) {
      return checkOut!.difference(checkIn!);
    }
    return Duration.zero;
  }

  AttendanceRecord copyWith({
    String? dateKey,
    DateTime? checkIn,
    DateTime? checkOut,
  }) {
    return AttendanceRecord(
      dateKey: dateKey ?? this.dateKey,
      checkIn: checkIn ?? this.checkIn,
      checkOut: checkOut ?? this.checkOut,
    );
  }

  Map<String, dynamic> toJson() => {
        'dateKey': dateKey,
        'checkIn': checkIn?.toIso8601String(),
        'checkOut': checkOut?.toIso8601String(),
      };

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    return AttendanceRecord(
      dateKey: json['dateKey'] as String,
      checkIn: json['checkIn'] != null ? DateTime.parse(json['checkIn']) : null,
      checkOut:
          json['checkOut'] != null ? DateTime.parse(json['checkOut']) : null,
    );
  }
}

/// Layanan penyimpanan lokal
class AttendanceStorage {
  static const _key = 'attendance_records';

  /// Ambil semua record; disimpan sebagai Map<dateKey, record> di JSON
  static Future<Map<String, AttendanceRecord>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return {};
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return map.map((k, v) => MapEntry(k, AttendanceRecord.fromJson(v)));
  }

  static Future<void> saveAll(Map<String, AttendanceRecord> data) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonMap = data.map((k, v) => MapEntry(k, v.toJson()));
    await prefs.setString(_key, jsonEncode(jsonMap));
  }
}

/// Home
class HomeScreen extends StatefulWidget {
  final String displayName;
  const HomeScreen({super.key, required this.displayName});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, AttendanceRecord> _records = {};
  late final DateFormat _dfDate;
  late final DateFormat _dfTime;

  @override
  void initState() {
    super.initState();
    _dfDate = DateFormat.yMMMMEEEEd('id_ID');
    _dfTime = DateFormat.Hm(); // 24h
    _load();
  }

  String _todayKey() {
    final now = DateTime.now();
    final local = DateTime(now.year, now.month, now.day);
    return DateFormat('yyyy-MM-dd').format(local);
  }

  AttendanceRecord _todayRecord() {
    final key = _todayKey();
    return _records[key] ?? AttendanceRecord(dateKey: key);
  }

  Future<void> _load() async {
    final data = await AttendanceStorage.loadAll();
    setState(() {
      _records = data;
    });
  }

  Future<void> _saveToday(AttendanceRecord rec) async {
    final key = rec.dateKey;
    _records[key] = rec;
    await AttendanceStorage.saveAll(_records);
    setState(() {});
  }

  Future<void> _onCheckIn() async {
    final rec = _todayRecord();
    if (rec.checkIn != null) return;
    final now = DateTime.now();
    await _saveToday(rec.copyWith(checkIn: now));
  }

  Future<void> _onCheckOut() async {
    final rec = _todayRecord();
    if (rec.checkIn == null) {
      _showSnack('Silakan Check-in dulu.');
      return;
    }
    if (rec.checkOut != null) return;
    final now = DateTime.now();
    await _saveToday(rec.copyWith(checkOut: now));
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    return '${h}j ${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final today = _todayRecord();
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Aplikasi Presensi'),
        actions: [
          IconButton(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Reset Nama?'),
                  content: const Text(
                      'Ini akan menghapus nama yang tersimpan dan kembali ke halaman set nama.'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Batal'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Reset'),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                final prefs = await SharedPreferences.getInstance();
                await prefs.remove('display_name');
                if (context.mounted) {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(
                        builder: (_) =>
                            NameSetupScreen(onSaved: (name) async {
                              await prefs.setString('display_name', name);
                              if (context.mounted) {
                                Navigator.of(context).pushReplacement(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        HomeScreen(displayName: name),
                                  ),
                                );
                              }
                            })),
                    (_) => false,
                  );
                }
              }
            },
            icon: const Icon(Icons.person),
            tooltip: 'Ganti Nama',
          )
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Halo, ${widget.displayName} 👋',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              _dfDate.format(now),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),

            // Kartu Hari Ini
            Card(
              elevation: 1,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.today),
                        const SizedBox(width: 8),
                        Text(
                          'Presensi Hari Ini',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const Spacer(),
                        if (today.checkIn != null || today.checkOut != null)
                          TextButton(
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Reset Presensi Hari Ini?'),
                                  content: const Text(
                                      'Check-in & Check-out hari ini akan dihapus.'),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, false),
                                      child: const Text('Batal'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, true),
                                      child: const Text('Reset'),
                                    ),
                                  ],
                                ),
                              );
                              if (ok == true) {
                                await _saveToday(
                                    AttendanceRecord(dateKey: today.dateKey));
                                _showSnack('Presensi hari ini direset.');
                              }
                            },
                            child: const Text('Reset'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _InfoTile(
                            label: 'Check-in',
                            value: today.checkIn != null
                                ? _dfTime.format(today.checkIn!.toLocal())
                                : '—',
                            icon: Icons.login,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _InfoTile(
                            label: 'Check-out',
                            value: today.checkOut != null
                                ? _dfTime.format(today.checkOut!.toLocal())
                                : '—',
                            icon: Icons.logout,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Durasi: ${_formatDuration(today.duration)}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed:
                                today.checkIn == null ? _onCheckIn : null,
                            icon: const Icon(Icons.play_arrow),
                            label: const Text('Check-in'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: (today.checkIn != null &&
                                    today.checkOut == null)
                                ? _onCheckOut
                                : null,
                            icon: const Icon(Icons.stop),
                            label: const Text('Check-out'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),
            Text(
              'Riwayat',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            _HistoryList(
              records: _records.values.toList()
                ..sort((a, b) => b.dateKey.compareTo(a.dateKey)),
              dfDate: DateFormat('EEE, dd MMM yyyy', 'id_ID'),
              dfTime: _dfTime,
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Hapus Semua Riwayat?'),
                    content: const Text(
                        'Semua data presensi akan dihapus dari perangkat ini.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Batal'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Hapus'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await AttendanceStorage.saveAll({});
                  setState(() => _records.clear());
                  _showSnack('Riwayat terhapus.');
                }
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Hapus Riwayat'),
            ),
            const SizedBox(height: 48),
          ],
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  const _InfoTile(
      {required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          Icon(icon),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: Theme.of(context)
                      .textTheme
                      .labelMedium
                      ?.copyWith(color: Colors.grey[700])),
              Text(value, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ],
      ),
    );
  }
}

class _HistoryList extends StatelessWidget {
  final List<AttendanceRecord> records;
  final DateFormat dfDate;
  final DateFormat dfTime;

  const _HistoryList({
    required this.records,
    required this.dfDate,
    required this.dfTime,
  });

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: const Text('Belum ada riwayat.'),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: records.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final r = records[i];
        final date = DateTime.parse('${r.dateKey}T00:00:00');
        return ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Theme.of(context).dividerColor),
          ),
          title: Text(dfDate.format(date)),
          subtitle: Text(
            'In: ${r.checkIn != null ? dfTime.format(r.checkIn!.toLocal()) : '—'}'
            '  •  Out: ${r.checkOut != null ? dfTime.format(r.checkOut!.toLocal()) : '—'}',
          ),
          trailing: Text(
            r.duration == Duration.zero
                ? '—'
                : '${r.duration.inHours}j ${r.duration.inMinutes.remainder(60)}m',
            style: Theme.of(context).textTheme.labelLarge,
          ),
        );
      },
    );
  }
}
