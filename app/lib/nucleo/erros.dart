import 'package:supabase_flutter/supabase_flutter.dart';

/// Erro já traduzido para mostrar ao usuário.
class ErroApp implements Exception {
  final String codigo;
  final String mensagem;
  const ErroApp(this.codigo, this.mensagem);

  @override
  String toString() => 'ErroApp($codigo)';
}

const _generica = 'Algo deu errado. Tente de novo.';

/// Códigos lançados pelas RPCs (`raise exception '<codigo>'`). Cada fase acrescenta os seus.
const Map<String, String> _mensagens = {
  'erro_inesperado': _generica,
  'bolao_inexistente': 'Bolão não encontrado.',
  'sem_permissao': 'Você não tem permissão para isso.',
};

String mensagemDoCodigo(String codigo) => _mensagens[codigo] ?? _generica;

/// As RPCs sinalizam erros de negócio com SQLSTATE P0001 e o código na mensagem.
/// Qualquer outro erro do Postgres vira `erro_inesperado`, sem expor o texto cru.
ErroApp erroDePostgrest(PostgrestException e) {
  final codigo = e.code == 'P0001' ? e.message : 'erro_inesperado';
  return ErroApp(codigo, mensagemDoCodigo(codigo));
}
