// Integração TS ↔ Dart (F13): a conferência refeita no navegador pela verificação pública chega às
// mesmas contagens do domínio TS (`conferencia.ts`) e do banco (`interno.contagens_jogo`) sobre o
// vetor compartilhado vetores/conferencia.json.
import 'package:cota_certa/dominio/verificacao/conferencia.dart';
import 'package:cota_certa/dominio/verificacao/erro_verificacao.dart';
import 'package:flutter_test/flutter_test.dart';

import '../dominio/verificacao/vetores.dart';

Map<String, int> _mapa(Contagens c) => {
  'sena': c.sena,
  'quina': c.quina,
  'quadra': c.quadra,
};

void main() {
  final vetor = lerVetor('conferencia');

  test('paridade TS ↔ Dart: jogos de vetores/conferencia.json', () {
    final jogos = (vetor['jogos'] as List).cast<Map<String, dynamic>>();
    for (final caso in jogos) {
      final dezenas = (caso['dezenas'] as List).cast<int>();
      final sorteadas = (caso['sorteadas'] as List).cast<int>();
      final esperado = caso['esperado'] as Map<String, dynamic>;
      final r = conferirJogo(dezenas, sorteadas);
      expect(r.acertos, esperado['acertos'], reason: caso['nome'] as String);
      expect(r.faixa, esperado['faixa'], reason: caso['nome'] as String);
      expect(
        _mapa(contagensPorFaixa(dezenas.length, r.acertos)),
        esperado['contagens'],
        reason: caso['nome'] as String,
      );
    }
    expect(jogos, hasLength(greaterThanOrEqualTo(5)));
  });

  test('paridade TS ↔ Dart: lista com jogo registrado e omitido', () {
    final lista = vetor['lista'] as Map<String, dynamic>;
    final r = conferirLista([
      for (final j in (lista['jogos'] as List).cast<Map<String, dynamic>>())
        JogoConferencia(
          ordem: j['ordem'] as int,
          dezenas: (j['dezenas'] as List).cast<int>(),
          registrado: j['registrado'] as bool,
        ),
    ], (lista['sorteadas'] as List).cast<int>());
    final esperado = lista['esperado'] as Map<String, dynamic>;
    expect(_mapa(r.totais), esperado['totais']);
    expect(_mapa(r.teriaAcertado), esperado['teriaAcertado']);
  });

  test('paridade TS ↔ Dart: entradas inválidas', () {
    for (final caso
        in (vetor['invalidos'] as List).cast<Map<String, dynamic>>()) {
      expect(
        () => conferirJogo(
          (caso['dezenas'] as List).cast<int>(),
          (caso['sorteadas'] as List).cast<int>(),
        ),
        throwsA(
          isA<ErroVerificacao>().having(
            (e) => e.codigo,
            'codigo',
            caso['erro'],
          ),
        ),
        reason: caso['nome'] as String,
      );
    }
  });
}
