// Integração TS ↔ Dart: selo, compromisso e surpresinha do port Dart sobre os mesmos
// `vetores/selo.json`, `semente.json` e `montagem.json` do domínio TS ("Refaça o sorteio").
import 'package:cota_certa/dominio/verificacao/erro_verificacao.dart';
import 'package:cota_certa/dominio/verificacao/hash.dart';
import 'package:cota_certa/dominio/verificacao/jcs.dart';
import 'package:cota_certa/dominio/verificacao/selo.dart';
import 'package:cota_certa/dominio/verificacao/semente.dart';
import 'package:flutter_test/flutter_test.dart';

import '../dominio/verificacao/vetores.dart';

void main() {
  for (final c in lerVetor('selo')['casos'] as List) {
    test('selo (vetor TS): ${c['nome']}', () {
      final s = calcularSelo(ListaParaSelo.fromJson(c['entrada'] as Map<String, dynamic>));
      final e = c['esperado'];
      expect(
        [s.versao, s.canonico, s.hashHex, s.codigoPublico],
        [e['versao'], e['canonico'], e['hashHex'], e['codigoPublico']],
      );
    });
  }

  final v = lerVetor('semente');
  for (final c in v['compromisso'] as List) {
    test('compromisso (vetor TS): ${c['nome']}', () {
      final e = c['entrada'];
      expect(canonicalizar(['semente-v1', e['bolaoId'], e['sementeHex']]), c['canonico']);
      expect(compromissoSemente(e['bolaoId'] as String, e['sementeHex'] as String), c['esperado']);
      expect(
        compromissoSemente((e['bolaoId'] as String).toUpperCase(), e['sementeHex'] as String),
        c['esperado'],
      );
    });
  }

  test('primeiro bloco do fluxo de bytes (vetor TS)', () {
    final b = v['primeiroBloco'];
    expect(sha256Hex(b['entrada'] as String), b['sha256']);
  });

  for (final c in v['surpresinha'] as List) {
    test('surpresinha (vetor TS): ${c['nome']}', () {
      final e = c['entrada'];
      expect(
        gerarSurpresinha(
          e['sementeHex'] as String,
          e['contexto'] as String,
          e['quantidade'] as int,
          universo: (e['universo'] ?? 60) as int,
          dezenas: (e['dezenas'] ?? 6) as int,
        ),
        c['esperado'],
      );
    });
  }

  for (final c in v['invalidos'] as List) {
    test('semente recusa (vetor TS): ${c['nome']}', () {
      expect(
        () => gerarSurpresinha(c['entrada']['sementeHex'] as String, 'x', 1),
        throwsA(isA<ErroVerificacao>().having((e) => e.codigo, 'codigo', c['erro'])),
      );
    });
  }

  // "Refaça o sorteio": cada jogo de surpresinha montado no TS é reproduzido no Dart.
  final m = lerVetor('montagem');
  var refeitos = 0;
  for (final l in m['listas'] as List) {
    for (final j in (l['esperado']['jogos'] as List).where((j) => j['origem'] == 'surpresinha')) {
      refeitos++;
      test('refaz ${l['nome']} jogo ${j['ordem']}', () {
        final d = (j['dezenas'] as List).cast<int>();
        expect(
          gerarSurpresinha(
            m['sementeHex'] as String,
            j['contexto'] as String,
            1,
            dezenas: d.length,
          ).single,
          d,
        );
      });
    }
  }
  test('o vetor de montagem traz os 8 jogos de surpresinha', () => expect(refeitos, 8));
}
