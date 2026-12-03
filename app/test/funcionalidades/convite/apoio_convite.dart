// Apoio dos testes do convite: JSON como a Edge obter_convite devolve e repositório falso.
import 'package:cota_certa/funcionalidades/convite/dados/convite_repositorio.dart';
import 'package:cota_certa/nucleo/erros.dart';

Map<String, dynamic> resumoAbertoJson({
  int reservadas = 0,
  int pagas = 0,
  int total = 40,
  int maxPorPessoa = 4,
  int? participantes,
  int? disponiveis,
  bool exigeAprovacao = false,
  Map<String, dynamic>? minha,
  String fechaEm = '2026-12-30T21:00:00+00:00',
}) {
  final livres = total - reservadas - pagas;
  final disp = disponiveis ?? livres;
  return {
    'situacao': 'ok',
    'bolao': {
      'id': 'b1',
      'nome': 'Bolão da Firma 2026',
      'cor': 'floresta',
      'estado': 'aberto',
      'concurso': {
        'numero': 2950,
        'nome': 'Mega da Virada 2026',
        'sorteio_previsto_em': '2027-01-01T02:00:00+00:00',
        'encerra_apostas_em': '2026-12-31T20:00:00+00:00',
      },
      'organizador': {'nome_curto': 'Carlos A.', 'iniciais': 'CS', 'verificado': true},
      'cota_ct': 2500,
      'total_cotas': total,
      'max_por_pessoa': maxPorPessoa,
      'fecha_em': fechaEm,
      'exige_aprovacao': exigeAprovacao,
    },
    'contagens': {
      'livres': livres,
      'reservadas': reservadas,
      'pagas': pagas,
      'disponiveis': disp,
      'participantes': participantes ?? reservadas,
    },
    'lotado': disp < 1,
    'combinados': {
      'versao': 1,
      'hash_hex': 'ab' * 32,
      'itens': ['O prêmio é dividido por cota paga.', 'O organizador não cobra taxa.'],
    },
    'minha_situacao': minha,
  };
}

ResumoConvite resumoAberto({
  int reservadas = 0,
  int pagas = 0,
  int total = 40,
  int maxPorPessoa = 4,
  int? participantes,
  int? disponiveis,
  bool exigeAprovacao = false,
  Map<String, dynamic>? minha,
}) =>
    ResumoConvite.deJson(resumoAbertoJson(
      reservadas: reservadas,
      pagas: pagas,
      total: total,
      maxPorPessoa: maxPorPessoa,
      participantes: participantes,
      disponiveis: disponiveis,
      exigeAprovacao: exigeAprovacao,
      minha: minha,
    ));

ResumoConvite resumoNaoAberto(String estado) => ResumoConvite.deJson({
      'situacao': 'ok',
      'bolao': {'nome': 'Bolão da Firma 2026', 'estado': estado, 'fecha_em': '2026-12-30T21:00:00+00:00'},
      'lotado': false,
    });

/// Repositório falso: devolve [resumo] (ou lança [erro]) e registra as chamadas.
class ConviteFalso implements ConviteRepositorio {
  ConviteFalso({this.resumo, this.erro, this.reserva, this.erroReserva, this.fila, this.erroFila});
  ResumoConvite? resumo;
  Object? erro;
  ReservaFeita? reserva;
  Object? erroReserva;
  EntradaFila? fila;
  Object? erroFila;
  final chamadas = <String>[];
  final pedidos = <PedidoReserva>[];

  @override
  Future<ResumoConvite> obter(String codigo) async {
    chamadas.add('obter:$codigo');
    if (erro != null) throw erro!;
    return resumo ?? const ResumoConvite(situacao: SituacaoConvite.inexistente);
  }

  @override
  Future<ReservaFeita> reservar(PedidoReserva p) async {
    chamadas.add('reservar:${p.quantidade}:${p.chave}');
    pedidos.add(p);
    if (erroReserva != null) throw erroReserva!;
    return reserva ?? reservaFeita(quantidade: p.quantidade);
  }

  @override
  Future<ReservaFeita> aceitarOferta({required String filaId, required int quantidade, required String chave}) async {
    chamadas.add('aceitarOferta:$filaId:$quantidade');
    if (erroReserva != null) throw erroReserva!;
    return reserva ?? reservaFeita(quantidade: quantidade);
  }

  @override
  Future<EntradaFila> entrarFila(PedidoFila p) async {
    chamadas.add('entrarFila:${p.quantidade}');
    if (erroFila != null) throw erroFila!;
    return fila ?? const EntradaFila(filaId: 'f1', motivo: 'lotacao', posicao: 1);
  }

  @override
  Future<void> aceitarCombinados({required String bolaoId, required int versao}) async {
    chamadas.add('aceitarCombinados:$versao');
  }
}

ReservaFeita reservaFeita({int quantidade = 2}) => ReservaFeita(
      reservaId: 'r1',
      bolaoId: 'b1',
      numeros: [for (var i = 1; i <= quantidade; i++) i],
      expiraEm: DateTime.utc(2026, 12, 28, 13),
      totalCt: 2500 * quantidade,
    );

const erroSemConexao = ErroApp('sem_conexao', 'Sem conexão. Confira a internet e tente de novo.');
