import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';

class ThemeController extends GetxController {
  static const _key = 'theme';
  final _box = Hive.box('settings');

  late final mode = _saved.obs;

  ThemeMode get _saved => ThemeMode.values.firstWhere(
    (mode) => mode.name == _box.get(_key),
    orElse: () => ThemeMode.dark,
  );

  void setMode(ThemeMode value) {
    mode.value = value;
    _box.put(_key, value.name);
  }
}
