import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The main pages of the app.
enum AppPage {
  chat('Chat', Icons.forum_outlined, Icons.forum_rounded),
  models('Models', Icons.memory_outlined, Icons.memory_rounded),
  knowledge('Knowledge', Icons.menu_book_outlined, Icons.menu_book_rounded),
  api('API', Icons.cable_outlined, Icons.cable_rounded),
  settings('Settings', Icons.tune_outlined, Icons.tune_rounded);

  final String title;
  final IconData icon;
  final IconData selectedIcon;
  const AppPage(this.title, this.icon, this.selectedIcon);
}

/// The page that is open. Any part of the app can change it.
final currentPage = AppPage.chat.obs;
