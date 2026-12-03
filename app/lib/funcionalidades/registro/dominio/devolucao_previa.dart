List<int> previaDevolucao(int totalCt, List<int> numerosCotas) {
  if (numerosCotas.isEmpty) return const [];
  if (totalCt < 0) {
    throw ArgumentError.value(totalCt, 'totalCt', 'Total negativo');
  }
  final base = totalCt ~/ numerosCotas.length;
  final sobra = totalCt % numerosCotas.length;
  final porNumero = List.generate(numerosCotas.length, (i) => i)
    ..sort((a, b) => numerosCotas[a].compareTo(numerosCotas[b]));
  final parcelas = List.filled(numerosCotas.length, base);
  for (final i in porNumero.take(sobra)) {
    parcelas[i]++;
  }
  return parcelas;
}
