import 'notificacao_navegador.dart';

/// Implementação padrão fora do navegador (VM de testes, plataformas nativas).
class _NotificacaoIndisponivel implements NotificacaoNavegador {
  @override
  bool get suportado => false;

  @override
  bool get ehIos => false;

  @override
  bool get naTelaInicial => false;

  @override
  Future<String> permissao() async => 'denied';

  @override
  Future<Map<String, dynamic>?> pedirEAssinar(String vapidChavePublica) async => null;

  @override
  Future<String?> endpointAtual() async => null;
}

NotificacaoNavegador criarNotificacaoNavegador() => _NotificacaoIndisponivel();
