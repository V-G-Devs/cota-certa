/// Erro da verificação no app. Mesmos códigos `snake_case` do domínio TS (`ErroDominio`).
class ErroVerificacao implements Exception {
  final String codigo;
  const ErroVerificacao(this.codigo);

  @override
  String toString() => 'ErroVerificacao($codigo)';
}
