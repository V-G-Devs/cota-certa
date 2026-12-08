// Repositório falso do beta do AbacatePay para os testes de tela.
import 'package:cota_certa/funcionalidades/abacatepay/dados/abacatepay_repositorio.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

ConexaoAbacatePay conexao(String status, {String taxa = 'organizador'}) =>
    ConexaoAbacatePay(status: status, saqueDeclaradoAusente: true, taxaPolitica: taxa, ambiente: 'dev');

class AbacatePayFalso implements AbacatePayRepositorio {
  AbacatePayFalso({this.beta = true, this.conexaoAtual, this.statusVerificar = 'testando'});
  bool beta;
  ConexaoAbacatePay? conexaoAtual;
  String statusVerificar;
  final List<Map<String, Object?>> conectados = [];
  int verificacoes = 0;
  int desconexoes = 0;
  Object? erroNaConexao;

  @override
  Future<bool> noBeta() async => beta;

  @override
  Future<ConexaoAbacatePay?> minhaConexao() async {
    final e = erroNaConexao;
    if (e != null) throw e;
    return conexaoAtual;
  }

  @override
  Future<PixTesteConexao> conectar({required String chave, required String taxaPolitica}) async {
    conectados.add({'chave': chave, 'taxa': taxaPolitica});
    conexaoAtual = conexao('testando', taxa: taxaPolitica);
    return const PixTesteConexao(brCode: '00020126PIXTESTE', valorCt: 100);
  }

  @override
  Future<String> verificar() async {
    verificacoes++;
    if (statusVerificar == 'ativa') conexaoAtual = conexao('ativa', taxa: conexaoAtual?.taxaPolitica ?? 'organizador');
    return statusVerificar;
  }

  @override
  Future<void> desconectar() async {
    desconexoes++;
    conexaoAtual = null;
  }
}

List<Override> overridesAbacatePay(AbacatePayFalso repo) => [abacatepayRepositorioProvider.overrideWithValue(repo)];
