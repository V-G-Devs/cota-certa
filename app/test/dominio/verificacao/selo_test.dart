import 'package:cota_certa/dominio/verificacao/erro_verificacao.dart';
import 'package:cota_certa/dominio/verificacao/selo.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher _erro(String codigo) =>
    throwsA(isA<ErroVerificacao>().having((e) => e.codigo, 'codigo', codigo));

ListaParaSelo _lista({
  String bolaoId = '00000000-0000-0000-0000-000000000001',
  String seladaEm = '2026-12-30T23:04:00Z',
  List<JogoParaSelo>? jogos,
}) => ListaParaSelo(
  bolaoId: bolaoId,
  concurso: 3100,
  configVersao: 1,
  formato: 'so6',
  seladaEm: seladaEm,
  jogos:
      jogos ??
      const [
        JogoParaSelo(ordem: 1, dezenas: [6, 10, 17, 23, 41, 58], custoCt: 600),
        JogoParaSelo(ordem: 2, dezenas: [3, 10, 17, 29, 44, 51], custoCt: 600),
      ],
);

void main() {
  test('vetor C028-3EBE montado à mão', () {
    final s = calcularSelo(_lista());
    expect(s.codigoPublico, 'C028-3EBE');
    expect(s.hashHex, 'c0283ebe86253a58fc48ec3d7e73b1f273268b6291e2fdcc66126eaa2b33e541');
    expect(s.versao, 'v1');
  });

  test('Review Focus 2: UUID em maiúsculas e dezenas fora de ordem não mudam o selo', () {
    const id = 'a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d';
    final minusculo = calcularSelo(_lista(bolaoId: id));
    final maiusculo = calcularSelo(
      _lista(
        bolaoId: id.toUpperCase(),
        jogos: const [
          JogoParaSelo(ordem: 1, dezenas: [58, 41, 23, 17, 10, 6], custoCt: 600),
          JogoParaSelo(ordem: 2, dezenas: [51, 44, 29, 17, 10, 3], custoCt: 600),
        ],
      ),
    );
    expect(maiusculo.canonico, minusculo.canonico);
    expect(maiusculo.hashHex, minusculo.hashHex);
    expect(minusculo.canonico, contains('"bolao_id":"$id"'));
  });

  test('trocar a ordem de dois jogos muda o hash', () {
    final trocada = calcularSelo(
      _lista(
        jogos: const [
          JogoParaSelo(ordem: 1, dezenas: [3, 10, 17, 29, 44, 51], custoCt: 600),
          JogoParaSelo(ordem: 2, dezenas: [6, 10, 17, 23, 41, 58], custoCt: 600),
        ],
      ),
    );
    expect(trocada.codigoPublico, isNot('C028-3EBE'));
  });

  test('selo recusa lista inválida e data fora do formato', () {
    expect(() => calcularSelo(_lista(jogos: const [])), _erro('lista_invalida'));
    expect(
      () => calcularSelo(
        _lista(
          jogos: const [
            JogoParaSelo(ordem: 1, dezenas: [1, 1, 2, 3, 4, 5], custoCt: 600),
          ],
        ),
      ),
      _erro('lista_invalida'),
    );
    expect(
      () => calcularSelo(
        _lista(
          jogos: const [
            JogoParaSelo(ordem: 1, dezenas: [1, 2, 3, 4, 5, 61], custoCt: 600),
          ],
        ),
      ),
      _erro('lista_invalida'),
    );
    expect(
      () => calcularSelo(
        _lista(
          jogos: const [
            JogoParaSelo(ordem: 1, dezenas: [1, 2, 3, 4, 5, 6], custoCt: 600),
            JogoParaSelo(ordem: 1, dezenas: [7, 8, 9, 10, 11, 12], custoCt: 600),
          ],
        ),
      ),
      _erro('lista_invalida'),
    );
    expect(() => calcularSelo(_lista(seladaEm: '2026-12-30 20:04')), _erro('data_invalida'));
    expect(
      () => calcularSelo(_lista(seladaEm: '2026-12-30T23:04:00.000Z')),
      _erro('data_invalida'),
    );
  });

  test('fromJson lê as chaves camelCase do vetor', () {
    final l = ListaParaSelo.fromJson({
      'bolaoId': 'x',
      'concurso': 1,
      'configVersao': 2,
      'formato': 'so6',
      'seladaEm': '2026-12-30T23:04:00Z',
      'jogos': [
        {
          'ordem': 1,
          'dezenas': [1, 2, 3, 4, 5, 6],
          'custoCt': 600,
        },
      ],
    });
    expect(
      [l.bolaoId, l.concurso, l.configVersao, l.jogos.single.dezenas],
      [
        'x',
        1,
        2,
        [1, 2, 3, 4, 5, 6],
      ],
    );
  });
}
