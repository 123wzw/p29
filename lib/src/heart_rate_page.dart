import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'ble_manager.dart';
import 'heart_rate_parser.dart';
import 'waveform_painter.dart';

class HeartRatePage extends StatefulWidget {
  const HeartRatePage({super.key});

  @override
  State<HeartRatePage> createState() => _HeartRatePageState();
}

class _HeartRatePageState extends State<HeartRatePage>
    with SingleTickerProviderStateMixin {
  final BleManager _ble = BleManager();

  // Heart-rate data
  int _bpm = 0;
  int? _energy;
  List<double> _rrIntervals = const <double>[];
  final List<double> _wavePoints = <double>[];
  static const int _maxWavePoints = 200;

  // UI state
  BleState _state = BleState.idle;
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    _ble.stateStream.listen((BleState s) {
      if (!mounted) return;
      setState(() => _state = s);
    });

    _ble.heartRateStream.listen((HeartRateMeasurement m) {
      if (!mounted) return;
      setState(() {
        _bpm = m.bpm;
        _energy = m.energyExpended;
        _rrIntervals = m.rrIntervals;
        _wavePoints.add(m.bpm.toDouble());
        if (_wavePoints.length > _maxWavePoints) {
          _wavePoints.removeRange(0, _wavePoints.length - _maxWavePoints);
        }
      });
      if (_bpm > 0) {
        _pulseController.forward(from: 0);
      }
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F1419),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F1419),
        elevation: 0,
        title: const Text('心率监测'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _ble.disconnect,
        ),
        actions: <Widget>[
          _buildStatusChip(),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _buildBpmCard(),
            _buildWaveformPanel(),
            _buildStatsRow(),
            const Spacer(),
            _buildBottomHint(),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  // ---- UI sub-builders ----

  Widget _buildStatusChip() {
    Color color;
    String text;
    switch (_state) {
      case BleState.connected:
        color = Colors.green;
        text = '已连接';
      case BleState.connecting:
        color = Colors.orange;
        text = '连接中...';
      case BleState.scanning:
        color = Colors.cyan;
        text = '扫描中';
      case BleState.disconnected:
        color = Colors.red;
        text = '已断开';
      case BleState.error:
        color = Colors.redAccent;
        text = '错误';
      case BleState.idle:
        color = Colors.grey;
        text = '空闲';
    }
    return Container(
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(color: color, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildBpmCard() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.symmetric(vertical: 24),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2028),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: <Widget>[
          AnimatedBuilder(
            animation: _pulseController,
            builder: (BuildContext context, Widget? child) {
              return Transform.scale(
                scale: 1.0 + _pulseController.value * 0.08,
                child: child,
              );
            },
            child: Icon(Icons.favorite, size: 48, color: _bpm > 0 ? Colors.redAccent : Colors.grey),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                _bpm > 0 ? '$_bpm' : '--',
                style: const TextStyle(
                  fontSize: 72,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  height: 1,
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 12, left: 6),
                child: Text('BPM', style: TextStyle(color: Colors.white54, fontSize: 16)),
              ),
            ],
          ),
          if (_energy != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('能量消耗: $_energy kJ', style: const TextStyle(color: Colors.white54)),
            ),
        ],
      ),
    );
  }

  Widget _buildWaveformPanel() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(12),
      height: 180,
      decoration: BoxDecoration(
        color: const Color(0xFF1A2028),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: CustomPaint(
        painter: WaveformPainter(
          wavePoints: _wavePoints,
          color: Colors.tealAccent,
          maxPoints: _maxWavePoints,
        ),
        size: Size.infinite,
      ),
    );
  }

  Widget _buildStatsRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _StatTile(
              icon: Icons.timer,
              label: 'RR 间隔',
              value: _rrIntervals.isNotEmpty
                  ? '${(_rrIntervals.last * 1000).toStringAsFixed(0)} ms'
                  : '--',
              color: Colors.cyan,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _StatTile(
              icon: Icons.monitor_heart,
              label: '状态',
              value: _stateText,
              color: Colors.tealAccent,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _StatTile(
              icon: Icons.battery_full,
              label: '样本数',
              value: '${_wavePoints.length}',
              color: Colors.orangeAccent,
            ),
          ),
        ],
      ),
    );
  }

  String get _stateText {
    switch (_state) {
      case BleState.connected:
        return '正常';
      case BleState.connecting:
        return '连接中';
      case BleState.disconnected:
        return '断开';
      case BleState.scanning:
        return '扫描';
      default:
        return '--';
    }
  }

  Widget _buildBottomHint() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 24),
      child: Text(
        '提示: 当 App 进入后台再切回来时会自动重连设备',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white38, fontSize: 12),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2028),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// Silence unused import
typedef _MathRef = math.Random;
