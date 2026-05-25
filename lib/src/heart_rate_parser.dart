import 'dart:typed_data';

/// Parses the Heart Rate Measurement characteristic (UUID: 0x2A37)
/// according to the Bluetooth Heart Rate Profile specification.
///
/// Reference: https://www.bluetooth.com/specifications/specs/heart-rate-profile-1-0/
class HeartRateMeasurement {
  /// Heart beats per minute.
  final int bpm;

  /// True if the sensor detected skin contact.
  final bool sensorContact;

  /// True if the sensor supports contact detection.
  final bool contactSupported;

  /// Energy expended in kilo Joules (null if not present).
  final int? energyExpended;

  /// RR intervals in seconds (empty if not present).
  final List<double> rrIntervals;

  HeartRateMeasurement({
    required this.bpm,
    required this.sensorContact,
    required this.contactSupported,
    required this.energyExpended,
    required this.rrIntervals,
  });

  /// Parse a [ByteData] payload received from the 0x2A37 characteristic.
  static HeartRateMeasurement? parse(Uint8List bytes) {
    if (bytes.length < 2) return null;

    final ByteData data = ByteData.sublistView(bytes);
    int offset = 0;

    final int flags = data.getUint8(offset);
    offset += 1;

    final bool is16Bit = (flags & 0x01) != 0;
    final int bpm = is16Bit ? data.getUint16(offset, Endian.little) : data.getUint8(offset);
    offset += is16Bit ? 2 : 1;

    final bool contactSupported = (flags & 0x04) != 0;
    final bool sensorContact = (flags & 0x02) != 0;

    final bool energyExpendedPresent = (flags & 0x08) != 0;
    int? energyExpended;
    if (energyExpendedPresent) {
      energyExpended = data.getUint16(offset, Endian.little);
      offset += 2;
    }

    final bool rrIntervalsPresent = (flags & 0x10) != 0;
    final List<double> rrIntervals = <double>[];
    if (rrIntervalsPresent) {
      while (offset + 2 <= data.lengthInBytes) {
        final int value = data.getUint16(offset, Endian.little);
        rrIntervals.add(value / 1024.0);
        offset += 2;
      }
    }

    return HeartRateMeasurement(
      bpm: bpm,
      sensorContact: sensorContact,
      contactSupported: contactSupported,
      energyExpended: energyExpended,
      rrIntervals: rrIntervals,
    );
  }
}
