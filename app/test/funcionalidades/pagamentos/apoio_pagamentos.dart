import 'dart:async';

import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/funcionalidades/pagamentos/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/pagamentos/dados/pagamentos_repositorio.dart';
import 'package:cota_certa/funcionalidades/pagamentos/estado/pagamentos_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';

PixCota pixDeTeste({
  String pagamentoId = 'p1',
  String txid = 'FIRMA26C07',
  String brCode = '00020126360014br.gov.bcb.pix0114+5511987654321520400005303986540550.005802BR5914CARLOS A SILVA6009SAO PAULO62140510FIRMA26C07630495A1',
  String nome = 'Carlos A. Silva',
  String mascara = '(11) *****-4321',
  int valorCt = 5000,
  String estado = 'aguardando',
  DateTime? expiraEm,
  AvisoChavePendente? avisoChave,
  String modo = 'simples',
  String? avisoRecebedor,
}) => PixCota(
  modo: modo,
  avisoRecebedor: avisoRecebedor,
  pagamentoId: pagamentoId,
  txid: txid,
  brCode: brCode,
  nomeRecebedor: nome,
  mascaraChave: mascara,
  valorCt: valorCt,
  expiraEm: expiraEm ?? DateTime.utc(2026, 12, 29, 12),
  estado: estado,
  avisoChave: avisoChave,
);

class RepoFalso implements PagamentosRepositorio {
  RepoFalso({
    this.pix,
    this.erroPix,
    this.erroInformar,
    this.pessoas,
    this.erroPessoas,
    this.resultadoConciliar,
    this.erroAlterar,
    this.textoSemPagos = '3 de 10 cotas pagas no Bolão da Firma. Faltam 7 cotas e fecha em 30/12 às 18:00. Reserve ou acompanhe: https://cotacerta.app/b/FIRMA26',
    this.textoComPagos = '3 de 10 cotas pagas no Bolão da Firma. Faltam 7 cotas e fecha em 30/12 às 18:00. Já pagaram: Ana (2), Bruno (1). Reserve ou acompanhe: https://cotacerta.app/b/FIRMA26',
    this.erroLembrete,
    this.estadoPagamento,
    this.resumoAbacatePay = const ResumoAbacatePay(modoPix: 'simples', recebidoCt: 0, taxasCt: 0),
  });

  /// Estado lido por `estadoPagamentoReserva` (D02); null = o estado do [pix].
  EstadoPagamento? estadoPagamento;
  ResumoAbacatePay resumoAbacatePay;

  /// Broadcast `pagamento_atualizado` simulado: o teste chama `mudancas.add(...)`.
  final mudancas = StreamController<String>.broadcast();

  PixCota? pix;
  Object? erroPix;
  Object? erroInformar;
  Map<String, dynamic>? pessoas;
  Object? erroPessoas;
  Map<String, dynamic>? resultadoConciliar;
  Object? erroAlterar;
  String textoSemPagos;
  String textoComPagos;
  Object? erroLembrete;

  final chamadas = <String>[];

  /// Chaves de idempotência recebidas em `registrarDevolucao`, na ordem.
  final chavesDevolucao = <String>[];

  /// Quantas chamadas de `registrarDevolucao` falham por falta de rede antes de dar certo.
  int falhasDevolucao = 0;
  List<Map<String, dynamic>> ultimoLote = const [];

  /// Chaves de idempotência recebidas por ação (`conciliar`, `alterarRecebedor`, `desistir`,
  /// `transferir`), na ordem, e quantas chamadas de cada ação falham por falta de rede.
  final chavesPorAcao = <String, List<String>>{};
  final falhasPorAcao = <String, int>{};

  void _registrarChave(String acao, String chave) {
    chavesPorAcao.putIfAbsent(acao, () => []).add(chave);
    final falhas = falhasPorAcao[acao] ?? 0;
    if (falhas > 0) {
      falhasPorAcao[acao] = falhas - 1;
      throw const ErroApp('sem_conexao', 'Sem conexão.');
    }
  }

  @override
  Future<PixCota> gerarPix(String reservaId, String chaveRepeticao) async {
    chamadas.add('gerarPix:$reservaId');
    if (erroPix != null) throw erroPix!;
    return pix ?? pixDeTeste();
  }

  @override
  Future<String?> minhaReservaPendente(String bolaoId) async => null;

  @override
  Future<String> informarPagamento(String reservaId) async {
    chamadas.add('informar:$reservaId');
    if (erroInformar != null) throw erroInformar!;
    return 'informado';
  }

  @override
  Future<Map<String, dynamic>> conciliar(String bolaoId, List<Map<String, dynamic>> itens, String chave) async {
    chamadas.add('conciliar:$bolaoId:${itens.length}');
    ultimoLote = List<Map<String, dynamic>>.from(itens);
    _registrarChave('conciliar', chave);
    if (resultadoConciliar != null) return resultadoConciliar!;
    return {
      'itens': [
        for (final i in itens) {'reserva_id': i['reserva_id'], 'ok': true, 'estado': 'confirmado'},
      ],
    };
  }

  @override
  Future<void> confirmarAvisoPix(String bolaoId, String versaoId) async {
    chamadas.add('confirmarAviso:$bolaoId:$versaoId');
    if (pix != null) {
      pix = PixCota(
        pagamentoId: pix!.pagamentoId,
        txid: pix!.txid,
        brCode: pix!.brCode,
        nomeRecebedor: pix!.nomeRecebedor,
        mascaraChave: pix!.mascaraChave,
        valorCt: pix!.valorCt,
        expiraEm: pix!.expiraEm,
        estado: pix!.estado,
        avisoChave: null,
      );
    }
  }

  @override
  Future<Map<String, dynamic>> alterarRecebedor({
    required String bolaoId,
    required String tipo,
    required String chave,
    required String nome,
    required String motivo,
    required String chaveComando,
  }) async {
    chamadas.add('alterarRecebedor:$bolaoId:$tipo');
    _registrarChave('alterarRecebedor', chaveComando);
    if (erroAlterar != null) throw erroAlterar!;
    return {'versao_id': 'v2', 'versao': 2, 'mascara': 'c***@email.com'};
  }

  @override
  Future<void> registrarDesistencia(String reservaId, String motivo, String chave) async {
    chamadas.add('desistir:$reservaId');
    _registrarChave('desistir', chave);
  }

  @override
  Future<Map<String, dynamic>> registrarDevolucao(
    String ajusteId,
    int valorCt,
    String chave, {
    String? comprovanteId,
  }) async {
    chamadas.add('devolver:$ajusteId:$valorCt');
    chavesDevolucao.add(chave);
    if (falhasDevolucao > 0) {
      falhasDevolucao--;
      throw const ErroApp('sem_conexao', 'Sem conexão.');
    }
    return {'ajuste_id': ajusteId, 'estado': 'devolvido', 'valor_devolvido_ct': valorCt, 'saldo_ct': 0};
  }

  @override
  Future<void> transferirCota(String cotaId, String novoParticipanteId, String motivo, String chave) async {
    chamadas.add('transferir:$cotaId:$novoParticipanteId');
    _registrarChave('transferir', chave);
  }

  @override
  Future<Map<String, dynamic>> listarPessoas(String bolaoId, {String filtro = 'todos'}) async {
    chamadas.add('listarPessoas:$bolaoId:$filtro');
    if (erroPessoas != null) throw erroPessoas!;
    final base =
        pessoas ??
        {
          'visao': 'membro',
          'resumo': {'cotas_pagas': 0, 'total_cotas': 10},
          'pagos': [],
        };
    if (base['visao'] == 'organizador' && filtro != 'todos') {
      final todas = List<Map<String, dynamic>>.from(base['pessoas'] as List);
      final filtradas = todas.where((p) {
        final e = p['estado_exibicao'] as String?;
        return switch (filtro) {
          'informados' => e == 'informado',
          'reservados' => e == 'reservada',
          'pagos' => e == 'pago' || e == 'dinheiro' || e == 'autodeclarada',
          'divergentes' => e == 'divergente',
          'verificacao' => e == 'verificacao_pendente' || e == 'nao_localizado',
          _ => true,
        };
      }).toList();
      return {...base, 'pessoas': filtradas};
    }
    return base;
  }

  @override
  Future<EstadoPagamento> estadoPagamentoReserva(String reservaId) async {
    chamadas.add('estadoPagamento:$reservaId');
    return estadoPagamento ?? EstadoPagamento(estado: (pix ?? pixDeTeste()).estado);
  }

  @override
  Stream<String> mudancasPagamento(String bolaoId) => mudancas.stream;

  @override
  Future<ResumoAbacatePay> lerResumoAbacatePay(String bolaoId) async {
    chamadas.add('resumoAbacatePay:$bolaoId');
    return resumoAbacatePay;
  }

  @override
  Future<String> gerarTextoLembrete(String bolaoId, {bool incluirPagos = false}) async {
    chamadas.add('lembrete:$bolaoId:$incluirPagos');
    if (erroLembrete != null) throw erroLembrete!;
    return incluirPagos ? textoComPagos : textoSemPagos;
  }
}

Future<ProviderContainer> abrirPagamentos(
  WidgetTester t, {
  required String rota,
  required RepoFalso repo,
  List<Override> extras = const [],
}) async {
  t.view.physicalSize = const Size(1080, 2600);
  t.view.devicePixelRatio = 2.5;
  addTearDown(t.view.reset);
  return montarApp(
    t,
    local: rota,
    overrides: [
      ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      pagamentosRepositorioProvider.overrideWithValue(repo),
      ...extras,
    ],
  );
}
