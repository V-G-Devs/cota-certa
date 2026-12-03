import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Relógio injetável (testes usam um instante fixo).
final agoraProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Data no fuso de Brasília (UTC-3, sem horário de verão desde 2019), só dia.
DateTime diaEmBrasilia(DateTime instante) {
  final sp = instante.toUtc().subtract(const Duration(hours: 3));
  return DateTime.utc(sp.year, sp.month, sp.day);
}
