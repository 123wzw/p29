import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'ble_manager.dart';

class DeviceListPage extends StatefulWidget {
  const DeviceListPage({super.key});

  @override
  State<DeviceListPage> createState() => _DeviceListPageState();
}

class _DeviceListPageState extends State<DeviceListPage> {
  final BleManager _ble = BleManager();
  List<ScanResult> _results = const <ScanResult>[];
  BleState _state = BleState.idle;

  @override
  void initState() {
    super.initState();
    _ble.stateStream.listen((BleState s) {
      if (mounted) setState(() => _state = s);
    });
    _ble.scanResultsStream.listen((List<ScanResult> r) {
      if (mounted) setState(() => _results = r);
    });
    _ble.startScan();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F1419),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F1419),
        elevation: 0,
        title: const Text('BLE 心率设备'),
        actions: <Widget>[
          IconButton(
            icon: _state == BleState.scanning
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.refresh),
            onPressed: _state == BleState.scanning ? null : _ble.startScan,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_results.isEmpty && _state == BleState.scanning) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 48,
              height: 48,
              child: CircularProgressIndicator(color: Colors.tealAccent),
            ),
            SizedBox(height: 16),
            Text('正在扫描心率设备...', style: TextStyle(color: Colors.white70)),
          ],
        ),
      );
    }
    if (_results.isEmpty) {
      return const Center(
        child: Text('未发现设备', style: TextStyle(color: Colors.white54)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _results.length,
      itemBuilder: (BuildContext context, int index) {
        return _DeviceTile(result: _results[index]);
      },
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({required this.result});
  final ScanResult result;

  @override
  Widget build(BuildContext context) {
    final String name = result.device.platformName.isNotEmpty
        ? result.device.platformName
        : '(未知设备)';
    final String id = result.device.remoteId.str;
    final BleManager ble = BleManager();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2028),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: ListTile(
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.tealAccent.withOpacity(0.15),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.favorite, color: Colors.tealAccent),
        ),
        title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        subtitle: Text(id, style: const TextStyle(color: Colors.white54, fontSize: 12)),
        trailing: Text('${result.rssi} dBm', style: const TextStyle(color: Colors.white38)),
        onTap: () {
          ble.connect(result);
        },
      ),
    );
  }
}
