import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'ble_constants.dart';
import 'heart_rate_parser.dart';

/// State of the BLE connection lifecycle.
enum BleState { idle, scanning, connecting, connected, disconnected, error }

/// Manages BLE scanning, connecting, subscribing, and lifecycle-aware
/// auto-reconnection.  When the app is backgrounded the connection may be
/// dropped by the system; this manager detects the return-to-foreground
/// transition and reconnects automatically.
class BleManager with WidgetsBindingObserver {
  // ------------------------------------------------------------------
  // Internal state
  // ------------------------------------------------------------------
  BleState _state = BleState.idle;
  BluetoothDevice? _device;
  BluetoothCharacteristic? _heartRateChar;
  StreamSubscription<List<int>>? _charSubscription;
  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;
  StreamSubscription<List<ScanResult>>? _scanSubscription;

  final List<ScanResult> _scanResults = <ScanResult>[];

  // Remember the last-known device address so we can reconnect even if
  // the device object is lost.
  String? _lastDeviceId;

  // ------------------------------------------------------------------
  // Stream controllers used to notify the UI layer
  // ------------------------------------------------------------------
  final StreamController<BleState> _stateController =
      StreamController<BleState>.broadcast();
  final StreamController<List<ScanResult>> _scanResultsController =
      StreamController<List<ScanResult>>.broadcast();
  final StreamController<HeartRateMeasurement> _heartRateController =
      StreamController<HeartRateMeasurement>.broadcast();

  // ------------------------------------------------------------------
  // Public streams / getters
  // ------------------------------------------------------------------

  Stream<BleState> get stateStream => _stateController.stream;
  Stream<List<ScanResult>> get scanResultsStream => _scanResultsController.stream;
  Stream<HeartRateMeasurement> get heartRateStream => _heartRateController.stream;

  BleState get state => _state;
  List<ScanResult> get scanResults => List<ScanResult>.unmodifiable(_scanResults);
  BluetoothDevice? get device => _device;
  bool get isConnected => _state == BleState.connected;

  // ------------------------------------------------------------------
  // Singleton
  // ------------------------------------------------------------------
  static final BleManager _instance = BleManager._internal();
  factory BleManager() => _instance;
  BleManager._internal();

  // ------------------------------------------------------------------
  // Lifecycle registration – call once from the app's main widget
  // ------------------------------------------------------------------

  /// Attach the observer to the widget binding so that app lifecycle
  /// events (background / foreground) are delivered to [didChangeAppLifecycleState].
  void attach() {
    WidgetsBinding.instance.addObserver(this);
  }

  /// Detach the observer.  Typically not needed for the life of the app.
  void detach() {
    WidgetsBinding.instance.removeObserver(this);
  }

  // ------------------------------------------------------------------
  // App lifecycle – auto reconnect when foregrounded
  // ------------------------------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycleState) {
    switch (lifecycleState) {
      case AppLifecycleState.resumed:
        // App came back to the foreground.  Try to reconnect if we had
        // previously been connected to a device.
        if (_lastDeviceId != null && _state != BleState.connected) {
          _autoReconnect();
        }
      case AppLifecycleState.paused:
      // App went to the background.  The OS may keep the connection
      // alive, so we deliberately do NOT disconnect here.  We simply
      // rely on the connection-state listener to detect a drop.
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        break;
    }
  }

  // ------------------------------------------------------------------
  // Scanning
  // ------------------------------------------------------------------

  /// Start scanning for BLE devices that advertise the Heart Rate Service.
  Future<void> startScan() async {
    if (_state == BleState.scanning) return;
    _setState(BleState.scanning);
    _scanResults.clear();

    try {
      // Filter by service UUID 0x180D on the platform side when possible.
      await FlutterBluePlus.startScan(
        withServices: <Guid>[heartRateServiceGuid],
        timeout: const Duration(seconds: 15),
        androidUsesFineLocation: false,
      );

      _scanSubscription = FlutterBluePlus.scanResults.listen(
        (List<ScanResult> results) {
          // Keep only unique devices, preferring the strongest RSSI.
          final Map<String, ScanResult> map = <String, ScanResult>{};
          for (final ScanResult r in results) {
            if (r.device.remoteId.str.isEmpty) continue;
            final String id = r.device.remoteId.str;
            if (!map.containsKey(id) || r.rssi > map[id]!.rssi) {
              map[id] = r;
            }
          }
          _scanResults
            ..clear()
            ..addAll(map.values);
          _scanResults.sort(
              (ScanResult a, ScanResult b) => b.rssi.compareTo(a.rssi));
          _scanResultsController.add(_scanResults);
        },
        onError: (Object e) {
          _setState(BleState.error);
        },
      );
    } catch (_) {
      _setState(BleState.error);
    }
  }

  /// Stop an ongoing scan.
  Future<void> stopScan() async {
    await _scanSubscription?.cancel();
    _scanSubscription = null;
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
    if (_state == BleState.scanning) {
      _setState(BleState.idle);
    }
  }

  // ------------------------------------------------------------------
  // Connecting
  // ------------------------------------------------------------------

  /// Connect to the device produced by the given [ScanResult].
  Future<void> connect(ScanResult result) async {
    await stopScan();
    await disconnect();

    _device = result.device;
    _lastDeviceId = result.device.remoteId.str;
    _setState(BleState.connecting);

    try {
      await _device!.connect(timeout: const Duration(seconds: 10));
      // _listenConnectionState will drive the state machine from here.
    } catch (_) {
      _setState(BleState.error);
      rethrow;
    }
  }

  /// Disconnect the currently-connected device.
  Future<void> disconnect() async {
    await _charSubscription?.cancel();
    _charSubscription = null;
    _heartRateChar = null;
    await _connectionSubscription?.cancel();
    _connectionSubscription = null;
    if (_device != null) {
      try {
        await _device!.disconnect();
      } catch (_) {}
    }
    _device = null;
    if (_state != BleState.scanning) {
      _setState(BleState.disconnected);
    }
  }

  // ------------------------------------------------------------------
  // Discover services & subscribe to heart-rate measurement
  // ------------------------------------------------------------------

  Future<void> _discoverAndSubscribe() async {
    if (_device == null) return;
    try {
      final List<BluetoothService> services = await _device!.discoverServices();
      for (final BluetoothService svc in services) {
        if (svc.uuid == heartRateServiceGuid) {
          for (final BluetoothCharacteristic ch in svc.characteristics) {
            if (ch.uuid == heartRateMeasurementGuid) {
              _heartRateChar = ch;
              await _setNotify(true);
              _charSubscription = ch.lastValueStream.listen(
                _onHeartRateData,
                onError: (_) {},
              );
              return;
            }
          }
        }
      }
    } catch (_) {
      _setState(BleState.error);
    }
  }

  Future<void> _setNotify(bool enable) async {
    if (_heartRateChar == null) return;
    try {
      await _heartRateChar!.setNotifyValue(enable);
    } catch (_) {}
  }

  void _onHeartRateData(List<int> value) {
    if (value.isEmpty) return;
    final HeartRateMeasurement? m =
        HeartRateMeasurement.parse(Uint8List.fromList(value));
    if (m != null) {
      _heartRateController.add(m);
    }
  }

  // ------------------------------------------------------------------
  // Connection-state listener
  // ------------------------------------------------------------------

  void _listenConnectionState() {
    _connectionSubscription?.cancel();
    if (_device == null) return;
    _connectionSubscription =
        _device!.connectionState.listen((BluetoothConnectionState cs) {
      switch (cs) {
        case BluetoothConnectionState.connected:
          _setState(BleState.connected);
          _discoverAndSubscribe();
        case BluetoothConnectionState.disconnected:
          _charSubscription?.cancel();
          _charSubscription = null;
          _heartRateChar = null;
          _setState(BleState.disconnected);
      }
    });
  }

  // ------------------------------------------------------------------
  // Auto reconnect on foreground
  // ------------------------------------------------------------------

  Future<void> _autoReconnect() async {
    if (_lastDeviceId == null) return;
    // If the device object is still valid, reconnect through it.
    if (_device != null && _device!.remoteId.str == _lastDeviceId) {
      try {
        _setState(BleState.connecting);
        await _device!.connect(timeout: const Duration(seconds: 10));
        return;
      } catch (_) {
        _setState(BleState.error);
      }
    }
    // Otherwise, try to find the device from the system's connected-devices
    // list.  If it's not there we fall back to a fresh scan.
    try {
      final List<BluetoothDevice> connected =
          await FlutterBluePlus.connectedDevices;
      for (final BluetoothDevice d in connected) {
        if (d.remoteId.str == _lastDeviceId) {
          _device = d;
          _setState(BleState.connecting);
          await d.connect(timeout: const Duration(seconds: 10));
          return;
        }
      }
    } catch (_) {}
    // Last resort: re-scan and auto-connect to the remembered address.
    _rescanAndReconnect();
  }

  Future<void> _rescanAndReconnect() async {
    if (_state == BleState.scanning) return;
    _setState(BleState.scanning);
    try {
      await FlutterBluePlus.startScan(
        withServices: <Guid>[heartRateServiceGuid],
        timeout: const Duration(seconds: 10),
        androidUsesFineLocation: false,
      );
      _scanSubscription = FlutterBluePlus.scanResults.listen(
        (List<ScanResult> results) {
          for (final ScanResult r in results) {
            if (r.device.remoteId.str == _lastDeviceId) {
              connect(r);
              return;
            }
          }
        },
      );
    } catch (_) {
      _setState(BleState.error);
    }
  }

  // ------------------------------------------------------------------
  // Helpers
  // ------------------------------------------------------------------

  void _setState(BleState s) {
    if (_state == s) return;
    _state = s;
    _stateController.add(s);
    // Whenever we successfully connect, ensure the connection-state
    // listener is wired up so we can react to drops immediately.
    if (s == BleState.connecting) {
      _listenConnectionState();
    }
  }

  /// Release all resources.  Call when the app is terminating.
  Future<void> dispose() async {
    detach();
    await _charSubscription?.cancel();
    await _connectionSubscription?.cancel();
    await _scanSubscription?.cancel();
    await _stateController.close();
    await _scanResultsController.close();
    await _heartRateController.close();
    await FlutterBluePlus.stopScan();
  }
}
