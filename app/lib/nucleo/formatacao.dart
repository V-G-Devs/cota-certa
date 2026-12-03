/// Formata centavos inteiros como reais (`R$ 1.234,56`), sem passar por `double`.
String formatarCentavos(int centavos) {
  final negativo = centavos < 0;
  final absoluto = negativo ? -centavos : centavos;
  final reais = (absoluto ~/ 100).toString();
  final resto = (absoluto % 100).toString().padLeft(2, '0');

  final milhares = StringBuffer();
  for (var i = 0; i < reais.length; i++) {
    if (i > 0 && (reais.length - i) % 3 == 0) milhares.write('.');
    milhares.write(reais[i]);
  }
  return '${negativo ? '-' : ''}R\$ $milhares,$resto';
}

/// Formata um instante como `dd/MM HH:mm` no horário de São Paulo.
///
/// Suposição: o Brasil não tem horário de verão desde 2019 (UTC−3 fixo). Se voltar,
/// trocar por `package:timezone` com `America/Sao_Paulo` sem mudar a assinatura.
String formatarDataHora(DateTime instante) {
  final sp = instante.toUtc().subtract(const Duration(hours: 3));
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(sp.day)}/${dois(sp.month)} ${dois(sp.hour)}:${dois(sp.minute)}';
}

/// Formata um instante como `dd/MM/aaaa` no horário de São Paulo (mesma suposição de UTC−3).
String formatarData(DateTime instante) {
  final sp = instante.toUtc().subtract(const Duration(hours: 3));
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(sp.day)}/${dois(sp.month)}/${sp.year}';
}
