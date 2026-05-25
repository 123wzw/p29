import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// Heart Rate Service (0x180D)
const Guid heartRateServiceGuid = Guid('0000180d-0000-1000-8000-00805f9b34fb');

/// Heart Rate Measurement characteristic (0x2A37)
const Guid heartRateMeasurementGuid = Guid('00002a37-0000-1000-8000-00805f9b34fb');

/// Returns true if the advertised service list contains the Heart Rate Service.
bool advertisesHeartRateService(ScanResult result) {
  return result.advertisementData.serviceGuids
      .any((Guid g) => g.toString().toLowerCase() == heartRateServiceGuid.toString().toLowerCase());
}
