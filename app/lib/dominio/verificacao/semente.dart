import 'erro_verificacao.dart';
import 'hash.dart';
import 'jcs.dart';

final _sementeHex = RegExp(r'^[0-9a-f]{64}$');

void _exigirSemente(String sementeHex) {
  if (!_sementeHex.hasMatch(sementeHex)) throw const ErroVerificacao('semente_invalida');
}

/// Compromisso da semente (`semente-v1`), port de `compromissoSemente` em `semente.ts`.
String compromissoSemente(String bolaoId, String sementeHex) {
  _exigirSemente(sementeHex);
  return sha256Hex(canonicalizar(['semente-v1', bolaoId.toLowerCase(), sementeHex]));
}

/// Surpresinha `sorteio-v1`, port de `gerarSurpresinha` em `semente.ts` (mesmo algoritmo,
/// síncrono). Fluxo de bytes = sha256(canonicalizar(['sorteio-v1', semente, contexto, c])) para
/// c = 0, 1, 2…; bytes >= 256 − (256 mod universo) descartados; valor = (b mod universo) + 1,
/// sem reposição; o fluxo continua entre os jogos; cada jogo sai em ordem crescente.
List<List<int>> gerarSurpresinha(
  String sementeHex,
  String contexto,
  int quantidade, {
  int universo = 60,
  int dezenas = 6,
}) {
  _exigirSemente(sementeHex);
  if (universo < 1 || universo > 255) throw const ErroVerificacao('parametro_invalido');
  if (dezenas < 1 || dezenas > universo) throw const ErroVerificacao('parametro_invalido');
  if (quantidade < 0) throw const ErroVerificacao('parametro_invalido');

  final limite = 256 - (256 % universo);
  var contador = 0;
  var bloco = const <int>[];
  var pos = 0;
  int proximoByte() {
    if (pos >= bloco.length) {
      bloco = sha256Bytes(canonicalizar(['sorteio-v1', sementeHex, contexto, contador]));
      contador++;
      pos = 0;
    }
    return bloco[pos++];
  }

  final jogos = <List<int>>[];
  for (var j = 0; j < quantidade; j++) {
    final escolhidas = <int>{};
    while (escolhidas.length < dezenas) {
      final b = proximoByte();
      if (b >= limite) continue;
      escolhidas.add((b % universo) + 1);
    }
    jogos.add(escolhidas.toList()..sort());
  }
  return jogos;
}
