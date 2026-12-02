// Integração TS ↔ Dart: o port Dart roda os mesmos `vetores/jcs.json` do domínio TS e chega aos
// mesmos bytes e hashes.
import 'dart:convert';

import 'package:cota_certa/dominio/verificacao/erro_verificacao.dart';
import 'package:cota_certa/dominio/verificacao/hash.dart';
import 'package:cota_certa/dominio/verificacao/jcs.dart';
import 'package:flutter_test/flutter_test.dart';

import '../dominio/verificacao/vetores.dart';

void main() {
  final v = lerVetor('jcs');

  for (final c in v['casos'] as List) {
    test('jcs (vetor TS): ${c['nome']}', () {
      final canonico = canonicalizar(c['entrada']);
      expect(canonico, c['canonico']);
      expect(utf8.encode(canonico), utf8.encode(c['canonico'] as String));
      expect(sha256Hex(canonico), c['sha256']);
    });
  }

  for (final c in v['invalidos'] as List) {
    test('jcs recusa (vetor TS): ${c['nome']}', () {
      expect(
        () => canonicalizar(c['entrada']),
        throwsA(isA<ErroVerificacao>().having((e) => e.codigo, 'codigo', c['erro'])),
      );
    });
  }
}
