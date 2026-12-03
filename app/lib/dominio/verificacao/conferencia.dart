import 'erro_verificacao.dart';

/// Port de `supabase/functions/_shared/dominio/conferencia.ts` (01 §8.3), mesmo vetor
/// `vetores/conferencia.json`. Roda no navegador na verificação pública.
class Contagens {
  final int sena;
  final int quina;
  final int quadra;
  const Contagens(this.sena, this.quina, this.quadra);

  Contagens operator +(Contagens o) =>
      Contagens(sena + o.sena, quina + o.quina, quadra + o.quadra);

  @override
  bool operator ==(Object other) =>
      other is Contagens &&
      other.sena == sena &&
      other.quina == quina &&
      other.quadra == quadra;

  @override
  int get hashCode => Object.hash(sena, quina, quadra);
}

class JogoConferencia {
  final int ordem;
  final List<int> dezenas;
  final bool registrado;
  const JogoConferencia({
    required this.ordem,
    required this.dezenas,
    required this.registrado,
  });
}

int _combinacoes(int n, int k) {
  if (k < 0 || k > n) return 0;
  var r = 1;
  for (var i = 1; i <= k; i++) {
    r = r * (n - k + i) ~/ i;
  }
  return r;
}

/// Apostas simples premiadas por faixa num jogo de `n` dezenas com `k` acertos.
Contagens contagensPorFaixa(int n, int k) {
  if (n < 6 || k < 0 || k > 6 || k > n) {
    throw const ErroVerificacao('parametro_invalido');
  }
  int q(int j) => _combinacoes(k, j) * _combinacoes(n - k, 6 - j);
  return Contagens(q(6), q(5), q(4));
}

bool _validas(List<int> dezenas) =>
    dezenas.every((d) => d >= 1 && d <= 60) &&
    dezenas.toSet().length == dezenas.length;

void _exigirSorteadas(List<int> sorteadas) {
  if (sorteadas.length != 6 || !_validas(sorteadas)) {
    throw const ErroVerificacao('dezenas_invalidas');
  }
}

int _acertos(List<int> dezenas, List<int> sorteadas) {
  if (dezenas.length < 6 || !_validas(dezenas)) {
    throw const ErroVerificacao('dezenas_invalidas');
  }
  final s = sorteadas.toSet();
  return dezenas.where(s.contains).length;
}

/// Acertos de um jogo e a maior faixa premiada.
({int acertos, String? faixa}) conferirJogo(
  List<int> dezenas,
  List<int> sorteadas,
) {
  _exigirSorteadas(sorteadas);
  final acertos = _acertos(dezenas, sorteadas);
  final c = contagensPorFaixa(dezenas.length, acertos);
  final faixa = c.sena > 0
      ? 'sena'
      : c.quina > 0
      ? 'quina'
      : c.quadra > 0
      ? 'quadra'
      : null;
  return (acertos: acertos, faixa: faixa);
}

/// `totais` soma só os jogos registrados; os demais vão para `teriaAcertado` (D-05).
({Contagens totais, Contagens teriaAcertado}) conferirLista(
  List<JogoConferencia> jogos,
  List<int> sorteadas,
) {
  _exigirSorteadas(sorteadas);
  var totais = const Contagens(0, 0, 0);
  var teria = const Contagens(0, 0, 0);
  for (final j in jogos) {
    final c = contagensPorFaixa(
      j.dezenas.length,
      _acertos(j.dezenas, sorteadas),
    );
    if (j.registrado) {
      totais += c;
    } else {
      teria += c;
    }
  }
  return (totais: totais, teriaAcertado: teria);
}
