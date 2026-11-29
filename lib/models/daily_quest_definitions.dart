// lib/models/daily_quest_definitions.dart
//
// Single source of truth for all daily quests.
// Only GPS-distance-based quests are defined here since the app
// tracks distance via Geolocator (no step counter integration).

import 'package:flutter/material.dart';

class DailyQuest {
  final String id; // Firestore key used in daily_quests_claimed map
  final String title;
  final String description;
  final double thresholdKm; // distance in km required to complete
  final int coinReward; // coins awarded on completion
  final IconData icon;
  final Color color;

  // Optional: only counts if the run started before this hour (24h).
  // null means any time of day is valid.
  final int? beforeHour;

  const DailyQuest({
    required this.id,
    required this.title,
    required this.description,
    required this.thresholdKm,
    required this.coinReward,
    required this.icon,
    required this.color,
    this.beforeHour,
  });
}

/// All active daily quests. Add or remove quests here — the rest of the
/// system (run_tracking_screen + home_screen) adapts automatically.
const List<DailyQuest> kDailyQuests = [
  DailyQuest(
    id: 'daily_distance_v3',
    title: 'Daily Explorer',
    description: 'Cover 2 km today',
    thresholdKm: 2.0,
    coinReward: 10,
    icon: Icons.wb_sunny,
    color: Color(0xFFFFD700),
  ),
];
