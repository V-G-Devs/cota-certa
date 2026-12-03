/// Simulação instantânea e offline do B02 (só jogos de 6). Equilibrado e Concentrado vêm da Edge
/// `simular_jogos` no B05. Dinheiro sempre em centavos inteiros.
class SimulacaoLocal {
  final int arrecadacaoCt;
  final int jogos;
  final int custoCt;
  final int sobraCt;
  const SimulacaoLocal({
    required this.arrecadacaoCt,
    required this.jogos,
    required this.custoCt,
    required this.sobraCt,
  });

  /// Dá para comprar ao menos um jogo (D-13.3).
  bool get suficiente => jogos > 0;
}

/// Quantos jogos de 6 a arrecadação cheia compra.
SimulacaoLocal simularSo6({required int cotaCt, required int totalCotas, required int precoBaseCt}) {
  final arrecadacao = cotaCt * totalCotas;
  final jogos = precoBaseCt <= 0 || arrecadacao <= 0 ? 0 : arrecadacao ~/ precoBaseCt;
  final custo = jogos * precoBaseCt;
  return SimulacaoLocal(arrecadacaoCt: arrecadacao, jogos: jogos, custoCt: custo, sobraCt: arrecadacao - custo);
}

/// Aba "Pelos jogos": valor da cota (arredondado para cima) para comprar `jogos` jogos de 6.
int cotaParaJogos({required int jogos, required int totalCotas, required int precoBaseCt}) {
  if (totalCotas <= 0 || jogos <= 0) return 0;
  final total = jogos * precoBaseCt;
  return (total + totalCotas - 1) ~/ totalCotas;
}
