// bus_spec.dart —— 注册表条目的 Dart 侧形状（与 ArkTS BusSpec.ets 的 name/params/returns 同构）。

class BusMethodSpec {
  const BusMethodSpec(this.name, this.params, this.returns);

  final String name;
  final String params;
  final String returns;

  @override
  String toString() => name + ' params=[' + params + '] returns=' + returns;
}
