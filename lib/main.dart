import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'src/ble_manager.dart';
import 'src/device_list_page.dart';
import 'src/heart_rate_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Attach the BLE manager to the widget binding so that it can observe
  // app lifecycle events and automatically reconnect when the app returns
  // from the background.
  BleManager().attach();

  runApp(const BleHeartRateApp());
}

class BleHeartRateApp extends StatefulWidget {
  const BleHeartRateApp({super.key});

  @override
  State<BleHeartRateApp> createState() => _BleHeartRateAppState();
}

class _BleHeartRateAppState extends State<BleHeartRateApp> {
  final BleManager _ble = BleManager();
  BleState _state = BleState.idle;

  @override
  void initState() {
    super.initState();
    _requestPermissions();
    _ble.stateStream.listen((BleState s) {
      if (mounted) setState(() => _state = s);
    });
  }

  Future<void> _requestPermissions() async {
    await <Permission>[
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.location,
    ].request();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'BLE 心率',
      theme: _buildTheme(),
      home: _buildHome(),
    );
  }

  ThemeData _buildTheme() {
    const Color background = Color(0xFF0F1419);
    const Color accent = Colors.tealAccent;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: const ColorScheme.dark(
        primary: accent,
        surface: Color(0xFF1A2028),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      textTheme: const TextTheme(
        bodyMedium: TextStyle(color: Colors.white70),
      ),
    );
  }

  Widget _buildHome() {
    // Show the heart-rate page once connected; otherwise show the scan list.
    if (_state == BleState.connected) {
      return const HeartRatePage();
    }
    return const DeviceListPage();
  }
}
