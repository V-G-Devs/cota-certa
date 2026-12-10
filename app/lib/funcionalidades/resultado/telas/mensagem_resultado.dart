import '../../convite/textos_convite.dart' show urlPublica;
import '../dados/resultado_repositorio.dart';

/// Formata as contagens em "1 sena · 1 quina · 3 quadras".
String formatarContagensFaixas(ResumoConferencia c) {
  final partes = <String>[];
  if (c.sena > 0) {
    partes.add('${c.sena} ${c.sena == 1 ? 'sena' : 'senas'}');
  }
  if (c.quina > 0) {
    partes.add('${c.quina} ${c.quina == 1 ? 'quina' : 'quinas'}');
  }
  if (c.quadra > 0) {
    partes.add('${c.quadra} ${c.quadra == 1 ? 'quadra' : 'quadras'}');
  }
  return partes.join(' · ');
}

/// Texto principal do banner de G02 e do resumo do aviso.
String resumoResultadoTexto(ResultadoBolao r) {
  if (r.premiado && r.resumo.totalPremios > 0) {
    return 'O bolão foi premiado! ${formatarContagensFaixas(r.resumo)}';
  }
  final n = r.contagem.jogosRegistrados;
  return 'Não foi dessa vez — $n ${n == 1 ? 'jogo conferido' : 'jogos conferidos'}';
}

/// Mensagem pronta para o grupo no WhatsApp a partir de G02.
String mensagemResultado(ResultadoBolao r, String nomeBolao, {String? bolaoId, String base = urlPublica}) {
  final dezenas = r.resultado?.dezenas
          .map((d) => d.toString().padLeft(2, '0'))
          .join(' ') ??
      '';
  final resumo = resumoResultadoTexto(r);
  final sufixoProvisorio = r.resultado != null && !r.resultado!.oficial
      ? ' (Provisório · aguardando confirmação)'
      : '';
  final link = bolaoId != null && bolaoId.isNotEmpty
      ? ' Veja todos os detalhes no app: $base/bolao/$bolaoId/resultado'
      : '';
  return 'Saiu o resultado do $nomeBolao$sufixoProvisorio! '
      'Dezenas: $dezenas. $resumo.$link';
}
