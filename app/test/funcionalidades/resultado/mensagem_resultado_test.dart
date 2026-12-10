import 'package:cota_certa/funcionalidades/resultado/dados/resultado_repositorio.dart';
import 'package:cota_certa/funcionalidades/resultado/telas/mensagem_resultado.dart';
import 'package:flutter_test/flutter_test.dart';

const _fixtureOficialPremiado = <String, dynamic>{
  'estado_bolao': 'sorteado',
  'registro_nao_declarado': false,
  'contagem': {
    'sorteio_previsto_em': '2026-12-31T23:00:00Z',
    'jogos_registrados': 150,
    'jogos_nao_registrados': 0,
    'codigo_publico': 'A3F9-77C2',
    'fotos_com_hash': 30,
    'cotas_pagas': 36,
    'total_pago_ct': 90000,
  },
  'resultado': {
    'versao': 1,
    'estado': 'oficial',
    'origem': 'api_caixa',
    'dezenas': [4, 10, 17, 29, 44, 55],
    'oficial_em': '2026-12-31T23:17:00Z',
    'faixas': {},
  },
  'premiado': true,
  'resumo': {'sena': 0, 'quina': 1, 'quadra': 3},
  'jogos': [],
};

const _fixtureSemPremio = <String, dynamic>{
  'estado_bolao': 'sorteado',
  'registro_nao_declarado': false,
  'contagem': {
    'sorteio_previsto_em': '2026-12-31T23:00:00Z',
    'jogos_registrados': 150,
    'jogos_nao_registrados': 0,
    'codigo_publico': 'A3F9-77C2',
    'fotos_com_hash': 30,
    'cotas_pagas': 36,
    'total_pago_ct': 90000,
  },
  'resultado': {
    'versao': 1,
    'estado': 'oficial',
    'origem': 'api_caixa',
    'dezenas': [4, 10, 17, 29, 44, 55],
    'oficial_em': '2026-12-31T23:17:00Z',
    'faixas': {},
  },
  'premiado': false,
  'resumo': {'sena': 0, 'quina': 0, 'quadra': 0},
  'jogos': [],
};

void main() {
  test('mensagemResultado resume as faixas do oficial', () {
    final r = ResultadoBolao.fromJson(_fixtureOficialPremiado);
    final texto = mensagemResultado(r, 'Bolão da Firma');
    expect(texto, contains('Bolão da Firma'));
    expect(texto, contains('04 10 17 29 44 55'));
    expect(texto, contains('O bolão foi premiado! 1 quina · 3 quadras'));
  });

  test('mensagemResultado trata resultado sem premio', () {
    final r = ResultadoBolao.fromJson(_fixtureSemPremio);
    final texto = mensagemResultado(r, 'Bolão da Firma');
    expect(texto, contains('Não foi dessa vez — 150 jogos conferidos'));
  });

  test('mensagemResultado aponta o link para a URL publica do ambiente', () {
    final r = ResultadoBolao.fromJson(_fixtureOficialPremiado);
    final texto = mensagemResultado(r, 'Bolão da Firma', bolaoId: 'abc', base: 'https://cota-certa-ensaio.pages.dev');
    expect(texto, endsWith('Veja todos os detalhes no app: https://cota-certa-ensaio.pages.dev/bolao/abc/resultado'));
    expect(texto, isNot(contains('cotacerta.app')));
  });
}
