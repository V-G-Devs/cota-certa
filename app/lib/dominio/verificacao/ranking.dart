import 'erro_verificacao.dart';
import 'hash.dart';
import 'jcs.dart';

final _sementeHex = RegExp(r'^[0-9a-f]{64}$');
const _versaoDesempate = 'ranking-desempate-v1';

void _exigirSemente(String sementeHex) {
  if (!_sementeHex.hasMatch(sementeHex)) {
    throw const ErroVerificacao('semente_invalida');
  }
}

/// Contagem agregada de votos de uma dezena, port de `VotoDezena` em `ranking.ts`.
class VotoDezena {
  final int dezena;
  final int votos;

  const VotoDezena({required this.dezena, required this.votos});

  @override
  bool operator ==(Object other) =>
      other is VotoDezena && other.dezena == dezena && other.votos == votos;

  @override
  int get hashCode => Object.hash(dezena, votos);

  @override
  String toString() => 'VotoDezena(dezena: $dezena, votos: $votos)';
}

/// Conta os votos das sugestões (um voto por participante por dezena, sem peso por cota).
/// Saída em ordem de transporte (votos desc, dezena asc). Port de `contarVotos`.
List<VotoDezena> contarVotos(List<List<int>> sugestoes) {
  final contagem = <int, int>{};
  for (final sugestao in sugestoes) {
    final distintas = sugestao.toSet();
    for (final dezena in distintas) {
      contagem[dezena] = (contagem[dezena] ?? 0) + 1;
    }
  }
  final resultado = [
    for (final e in contagem.entries) VotoDezena(dezena: e.key, votos: e.value),
  ];
  resultado.sort((a, b) {
    final cmp = b.votos.compareTo(a.votos);
    return cmp != 0 ? cmp : a.dezena.compareTo(b.dezena);
  });
  return resultado;
}

/// Chave determinística de desempate pela semente comprometida (L-35).
/// Port de `chaveDesempate` em `ranking.ts`.
String chaveDesempate(String sementeHex, int dezena) {
  _exigirSemente(sementeHex);
  return sha256Hex(canonicalizar({
    'dezena': dezena,
    'semente': sementeHex,
    'v': _versaoDesempate,
  }));
}

/// Ordena o ranking por votos decrescentes e, no empate, por `chaveDesempate` crescente.
/// Devolve só as dezenas. Port de `ordenarRanking` em `ranking.ts`.
List<int> ordenarRanking(List<VotoDezena> votos, String sementeHex) {
  _exigirSemente(sementeHex);
  final comChave = [
    for (final item in votos)
      (dezena: item.dezena, votos: item.votos, chave: chaveDesempate(sementeHex, item.dezena)),
  ];
  comChave.sort((a, b) {
    final cmp = b.votos.compareTo(a.votos);
    return cmp != 0 ? cmp : a.chave.compareTo(b.chave);
  });
  return [for (final item in comChave) item.dezena];
}
