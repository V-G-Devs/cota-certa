// Apoio dos testes do assistente de criação: JSON do rascunho, repositório falso e app montado.
import 'package:cota_certa/funcionalidades/criar_bolao/dados/criar_bolao_repositorio.dart';
import 'package:cota_certa/funcionalidades/criar_bolao/dados/modelos.dart';
import 'package:cota_certa/nucleo/relogio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size;

import '../../apoio/app_teste.dart';

/// Relógio dos testes: 02/12/2026 10:00 em Brasília.
final agoraDeTeste = DateTime.utc(2026, 12, 2, 13);

Map<String, dynamic> rascunhoJson({
  String id = 'b1',
  String nome = 'Bolão da Firma 2026',
  int cotaCt = 2500,
  int totalCotas = 40,
  int maxPorPessoa = 4,
  String fechaEm = '2026-12-30T21:00:00+00:00',
  String formato = 'so6',
  String modoNumeros = 'sugestoes',
  Map<String, dynamic>? chavePix,
  String passo = 'cotas',
  List<String>? combinados,
}) =>
    {
      'id': id,
      'nome': nome,
      'cor': 'floresta',
      'estado': 'rascunho',
      'concurso_id': 'c1',
      'codigo': 'FIRMA7KQ2',
      'cota_ct': cotaCt,
      'total_cotas': totalCotas,
      'max_por_pessoa': maxPorPessoa,
      'fecha_em': fechaEm,
      'conciliacao_ate': '2026-12-30T23:00:00+00:00',
      'selo_limite_em': '2026-12-31T01:00:00+00:00',
      'modo_numeros': modoNumeros,
      'formato': formato,
      'modo_pix': 'simples',
      'exige_aprovacao': false,
      'chave_pix': chavePix,
      'passo_rascunho': passo,
      'regras': {
        'selo': '04:00:00',
        'reserva': '48:00:00',
        'nome_max': 40,
        'nome_min': 3,
        'conciliacao': '02:00:00',
        'cota_min_ct': 100,
        'dezenas_max': 15,
        'preco_base_ct': 600,
        'cota_padrao_ct': 2500,
        'abacatepay_beta': false,
        'total_cotas_max': 100,
        'fechamento_maximo': '2026-12-30T20:00:00-03:00',
        'fechamento_padrao': '2026-12-30T18:00:00-03:00',
        'abertura_lotericas': '2026-12-31T08:00:00-03:00',
      },
      if (combinados != null) 'combinados': {'v': 'combinados-v1', 'itens': combinados},
    };

RascunhoBolao rascunhoDeTeste({
  int cotaCt = 2500,
  int totalCotas = 40,
  String formato = 'so6',
  Map<String, dynamic>? chavePix,
  List<String>? combinados,
}) =>
    RascunhoBolao.deJson(rascunhoJson(
      cotaCt: cotaCt,
      totalCotas: totalCotas,
      formato: formato,
      chavePix: chavePix,
      combinados: combinados,
    ));

/// Repositório falso: registra as chamadas que mudam algo e devolve o que o teste pedir.
class RepoFalso implements CriarBolaoRepositorio {
  RepoFalso({
    this.criarDevolve = (bolaoId: 'b1', codigo: 'FIRMA7KQ2'),
    RascunhoBolao? rascunho,
    this.editarLanca,
    this.publicarLanca,
    this.publicarDevolve = const BolaoPublicado(
      codigo: 'FIRMA7KQ2',
      compromissoHex: 'ab',
      urlConvite: 'https://cotacerta.app/b/FIRMA7KQ2',
    ),
    this.pixTeste = const PixTeste(
      copiaECola: '00020126330014br.gov.bcb.pix0111529982247256304ABCD',
      nomeRecebedor: 'Carlos A. Silva',
      mascara: '***.982.247-**',
    ),
    this.simulacao,
  }) : rascunho = rascunho ?? rascunhoDeTeste();

  final ({String bolaoId, String codigo}) criarDevolve;
  RascunhoBolao rascunho;
  final Object? Function(Map<String, Object?> campos)? editarLanca;
  final Object? publicarLanca;
  final BolaoPublicado publicarDevolve;
  final PixTeste pixTeste;
  final ResumoSimulacao Function(String formato)? simulacao;

  final List<String> chamadas = [];
  final List<Map<String, Object?>> camposEditados = [];
  final List<String> chavesCriar = [];
  final List<String> formatosSimulados = [];

  @override
  Future<List<ConcursoDisponivel>> concursos() async => [
        ConcursoDisponivel(
          id: 'c1',
          numero: 3100,
          nome: 'Mega da Virada 2026',
          sorteioPrevistoEm: DateTime.utc(2027, 1, 1, 14),
        ),
      ];

  @override
  Future<({String bolaoId, String codigo})> criar({
    required String nome,
    required String concursoId,
    required String cor,
    required String chave,
  }) async {
    chamadas.add('criar');
    chavesCriar.add(chave);
    return criarDevolve;
  }

  /// Erro que `ler` lança (ex.: sem rede), em vez de devolver o rascunho.
  Object? lerLanca;

  @override
  Future<RascunhoBolao> ler(String bolaoId) async {
    if (lerLanca != null) throw lerLanca!;
    return rascunho;
  }

  @override
  Future<RascunhoBolao> editar(String bolaoId, Map<String, Object?> campos) async {
    chamadas.add('editar');
    camposEditados.add(campos);
    final erro = editarLanca?.call(campos);
    if (erro != null) throw erro;
    return rascunho.comCombinados(const []); // como o servidor: a edição não traz os combinados
  }

  @override
  Future<ResumoSimulacao> simular(String bolaoId, {int ocupacaoPct = 100, String? formato}) async {
    final f = formato ?? rascunho.formato;
    formatosSimulados.add(f);
    return simulacao?.call(f) ??
        const ResumoSimulacao(
          arrecadacaoCt: 100000,
          jogos: 166,
          porTamanho: {6: 166},
          custoCt: 99600,
          sobraCt: 400,
          suficiente: true,
        );
  }

  @override
  Future<BolaoPublicado> publicar(String bolaoId, {required String chave}) async {
    chamadas.add('publicar');
    final erro = publicarLanca is Object? Function() ? (publicarLanca! as Object? Function())() : publicarLanca;
    if (erro != null) throw erro;
    return publicarDevolve;
  }

  @override
  Future<PixTeste> gerarPixTeste(String bolaoId) async {
    chamadas.add('gerarPixTeste');
    return pixTeste;
  }
}

/// Abre o app real logado, com o repositório falso, na [rota].
Future<ProviderContainer> abrirAssistente(
  WidgetTester t, {
  required String rota,
  required CriarBolaoRepositorio repo,
  List<Override> overrides = const [],
}) async {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  final c = await montarApp(
    t,
    overrides: [
      ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      criarBolaoRepositorioProvider.overrideWithValue(repo),
      agoraProvider.overrideWithValue(() => agoraDeTeste),
      ...overrides,
    ],
    local: rota,
  );
  await t.pumpAndSettle();
  return c;
}
