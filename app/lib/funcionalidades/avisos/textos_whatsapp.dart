import '../../nucleo/formatacao.dart';

String _horaSp(DateTime instante) {
  final dh = formatarDataHora(instante);
  final partes = dh.split(' ');
  return partes.length > 1 ? partes[1] : dh;
}

/// Mensagem pronta de WhatsApp quando o bolão fecha (02-frontend §4.2, D-04).
String textoAvisoFechamento({
  required String nomeBolao,
  required DateTime conciliacaoAte,
  required String link,
}) =>
    'O $nomeBolao fechou! Os jogos já foram montados. Vou confirmar os pagamentos até '
    '${_horaSp(conciliacaoAte)}; só entra quem estiver confirmado. Acompanhe: $link.';

/// Mensagem pronta de WhatsApp quando a lista é selada (02-frontend §4.2, D-04).
String textoListaSelada({
  required String nomeBolao,
  required int jogos,
  required int cotas,
  required int totalCt,
  required String codigoPublico,
  required String link,
}) =>
    'Lista selada no $nomeBolao! Montamos ${plural(jogos, 'jogo', 'jogos')} com '
    '${cotas == 1 ? 'a 1 cota paga' : 'as $cotas cotas pagas'} '
    '(${formatarCentavos(totalCt)}). Código público: $codigoPublico. '
    'Confira os jogos e a semente: $link.';

/// Mensagem pronta de WhatsApp quando sai o resultado (02-frontend §4.2, D-04).
String textoResultado({
  required String nomeBolao,
  required List<int> dezenas,
  required int jogos,
  required String resumoFaixas,
  required String link,
}) {
  final formatadas = dezenas.map((d) => d.toString().padLeft(2, '0')).join(' ');
  return 'Saiu o resultado do $nomeBolao! Dezenas: $formatadas. '
      'Conferimos os $jogos jogos: $resumoFaixas. Veja todos os detalhes no app: $link.';
}

/// Mensagem pronta de WhatsApp para pedir a chave Pix de quem ganhou prêmio (02-frontend §4.2).
/// Sem telefone nem valor individual de outro participante (D-14.3).
String textoPedirChavePremio({
  required String nomeParticipante,
  required String nomeBolao,
  required String link,
}) =>
    'Oi $nomeParticipante, o $nomeBolao foi premiado e sua parte está pronta para repasse. '
    'Cadastre sua chave Pix no Cota Certa para eu fazer o Pix: $link.';

/// Dados do bolão usados para escolher a mensagem pronta de WhatsApp do marco atual.
class DadosMarco {
  final String estado;
  final String nomeBolao;
  final String link;
  final DateTime? conciliacaoAte;
  final int? jogos;
  final int? cotasPagas;
  final int? totalPagoCt;
  final String? codigoPublico;
  final String? resumoFaixas;
  final List<int>? dezenasSorteadas;

  const DadosMarco({
    required this.estado,
    required this.nomeBolao,
    required this.link,
    this.conciliacaoAte,
    this.jogos,
    this.cotasPagas,
    this.totalPagoCt,
    this.codigoPublico,
    this.resumoFaixas,
    this.dezenasSorteadas,
  });
}

/// Escolhe o texto pronto conforme o estado do bolão. Devolve `null` fora dos marcos.
String? textoDoMarco(DadosMarco d) {
  switch (d.estado) {
    case 'fechado':
      final ate = d.conciliacaoAte;
      if (ate == null) return null;
      return textoAvisoFechamento(
        nomeBolao: d.nomeBolao,
        conciliacaoAte: ate,
        link: d.link,
      );
    case 'montado':
    case 'registrado':
      final codigo = d.codigoPublico;
      final jogos = d.jogos;
      final cotas = d.cotasPagas;
      final totalCt = d.totalPagoCt;
      if (codigo == null || codigo.isEmpty || jogos == null || cotas == null || totalCt == null) {
        return null;
      }
      return textoListaSelada(
        nomeBolao: d.nomeBolao,
        jogos: jogos,
        cotas: cotas,
        totalCt: totalCt,
        codigoPublico: codigo,
        link: d.link,
      );
    case 'sorteado':
    case 'rateado':
    case 'encerrado':
      final dezenas = d.dezenasSorteadas;
      final jogos = d.jogos;
      final resumo = d.resumoFaixas;
      if (dezenas == null || dezenas.isEmpty || jogos == null || resumo == null || resumo.isEmpty) {
        return null;
      }
      return textoResultado(
        nomeBolao: d.nomeBolao,
        dezenas: dezenas,
        jogos: jogos,
        resumoFaixas: resumo,
        link: d.link,
      );
    default:
      return null;
  }
}
