// bus_exception.dart —— 桥接总线业务错误解包（issue #511 B0）。
// ArkTS err 信封：{ kind: 'err', id, arktsCode, message, details }；
// arktsCode 原样带 ArkTS BusinessError.code，业务错误不抛 PlatformException。

class BusException implements Exception {
  BusException(this.arktsCode, this.message, [this.details]);

  final String arktsCode;
  final String message;
  final Object? details;

  @override
  String toString() => 'BusException(' + arktsCode + '): ' + message;
}
