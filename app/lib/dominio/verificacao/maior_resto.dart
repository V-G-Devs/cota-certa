import 'erro_verificacao.dart';

/// Port do algoritmo do domínio TS. BigInt preserva os produtos no navegador.
List<({BigInt valor, int ordem})> distribuirMaiorResto(
  BigInt total,
  List<int> pesos,
  List<int> desempate,
) {
  if (total.isNegative) throw const ErroVerificacao('total_invalido');
  if (pesos.isEmpty || pesos.length != desempate.length) {
    throw const ErroVerificacao('entrada_invalida');
  }
  if (desempate.toSet().length != desempate.length ||
      pesos.any((peso) => peso < 0)) {
    throw const ErroVerificacao('entrada_invalida');
  }
  final divisor = pesos.fold(
    BigInt.zero,
    (soma, peso) => soma + BigInt.from(peso),
  );
  if (divisor == BigInt.zero) throw const ErroVerificacao('pesos_invalidos');

  final produtos = [for (final peso in pesos) total * BigInt.from(peso)];
  final parcelas = [for (final produto in produtos) produto ~/ divisor];
  final restos = [for (final produto in produtos) produto % divisor];
  final ordem = List.generate(pesos.length, (i) => i)
    ..sort((a, b) {
      final resto = restos[b].compareTo(restos[a]);
      return resto == 0 ? desempate[a].compareTo(desempate[b]) : resto;
    });
  final faltam =
      (total - parcelas.fold(BigInt.zero, (soma, valor) => soma + valor))
          .toInt();
  final posicoes = List<int>.filled(pesos.length, 0);
  for (var i = 0; i < ordem.length; i++) {
    final indice = ordem[i];
    posicoes[indice] = i + 1;
    if (i < faltam) parcelas[indice] += BigInt.one;
  }
  return [
    for (var i = 0; i < parcelas.length; i++)
      (valor: parcelas[i], ordem: posicoes[i]),
  ];
}
