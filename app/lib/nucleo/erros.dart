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
  // F02 — banco base
  'nao_autenticado': 'Entre com seu celular para continuar.',
  'perfil_inexistente': 'Sua conta ainda não está pronta. Entre de novo.',
  'bolao_inexistente': 'Bolão não encontrado.',
  'sem_permissao': 'Você não tem permissão para fazer isso.',
  'papel_invalido': _generica,
  'config_indisponivel': 'Configuração indisponível. Tente mais tarde.',
  'config_invalida': _generica,
  'config_imutavel': _generica,
  'auditoria_imutavel': _generica,
  'jcs_valor_invalido': _generica,
  'dados_pessoais_no_evento': _generica,
  'idempotencia_conflito': 'Esta ação já foi feita com outros dados. Recarregue a página.',
  'comando_inexistente': _generica,
};

String mensagemDoCodigo(String codigo) => _mensagens[codigo] ?? _generica;

/// Se o código tem entrada própria no catálogo (mesmo que a mensagem seja a genérica).
bool codigoConhecido(String codigo) => _mensagens.containsKey(codigo);

/// As RPCs sinalizam erros de negócio com SQLSTATE P0001 e o código na mensagem.
/// Qualquer outro erro do Postgres vira `erro_inesperado`, sem expor o texto cru.
ErroApp erroDePostgrest(PostgrestException e) {
  final codigo = e.code == 'P0001' ? e.message : 'erro_inesperado';
  return ErroApp(codigo, mensagemDoCodigo(codigo));
}
