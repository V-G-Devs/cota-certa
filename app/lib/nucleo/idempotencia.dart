import 'package:uuid/uuid.dart';

/// Chaves de idempotência por ação de uma tela.
///
/// Cada ação (por exemplo `x14:<pagamento>:confirmar`) recebe uma chave, que é reenviada
/// quando a pessoa repete a ação depois de uma falha de rede: o servidor deduplica pela chave
/// e devolve a mesma resposta, em vez de recusar pelo estado. Só depois de [concluir] a ação
/// (resposta recebida) repetir vira outra ação, com chave nova.
class ChavesDeAcao {
  ChavesDeAcao({String Function()? gerar}) : _gerar = gerar ?? (() => const Uuid().v4());

  final String Function() _gerar;
  final _chaves = <String, String>{};

  /// Chave da [acao]: a mesma até que a ação seja concluída.
  String para(String acao) => _chaves.putIfAbsent(acao, _gerar);

  /// Marca a [acao] como concluída; a próxima vez é outra ação.
  void concluir(String acao) => _chaves.remove(acao);
}
