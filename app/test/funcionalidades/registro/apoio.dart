import 'package:cota_certa/funcionalidades/registro/dados/folha_cache_local.dart';
import 'package:cota_certa/funcionalidades/registro/dados/modelos.dart';
import 'package:cota_certa/funcionalidades/registro/dados/registro_repositorio.dart';
import 'package:cota_certa/nucleo/erros.dart';

class MemoriaRegistro implements ArmazenamentoLocal {
  final _dados = <String, String>{};

  @override
  Future<String?> ler(String chave) async => _dados[chave];

  @override
  Future<void> gravar(String chave, String valor) async =>
      _dados[chave] = valor;
}

FolhaRegistro folhaDeTeste({bool podeEditar = true, int registrados = 4}) =>
    FolhaRegistro.deJson({
      'bolao_id': 'bolao',
      'nome_bolao': 'Virada dos amigos',
      'organizador_nome': 'Ana',
      'concurso': 0,
      'fuso': 'America/Sao_Paulo',
      'estado': 'montado',
      'codigo_publico': 'A1B2-C3D4',
      'selada_em': '2026-12-30T20:04:00-03:00',
      'jogos_por_volante': 3,
      'limite_registro': '2026-12-31T17:00:00-03:00',
      'sorteio_previsto_em': '2026-12-31T20:00:00-03:00',
      'esperado_ct': 90000,
      'preco_base_ct': 600,
      'total_jogos': 150,
      'registrados': registrados,
      'nao_registrados': 0,
      'pode_editar': podeEditar,
      'jogos': [
        for (var ordem = 1; ordem <= 150; ordem++)
          {
            'jogo_id': 'jogo$ordem',
            'ordem': ordem,
            'volante': (ordem - 1) ~/ 3 + 1,
            'dezenas': [4, 10, 17, 29, 44, 55],
            'custo_ct': 600,
            'status': ordem <= registrados ? 'registrado' : 'pendente',
            'versao': ordem <= registrados ? 1 : null,
          },
      ],
    });

class RegistroFalso extends RegistroRepositorio {
  RegistroFalso(this.folha)
    : super(rpc: (_, _) async => null, urlBase: 'https://supabase.local');

  FolhaRegistro folha;
  bool online = true;
  ErroApp? erroAoLer;
  ErroApp? erroAoMarcar;
  final marcadas = <(String, int, String)>[];

  @override
  Future<FolhaRegistro> lerFolha(String bolaoId) async {
    if (!online) throw const ErroApp('sem_conexao', 'Sem conexão.');
    if (erroAoLer case final erro?) throw erro;
    return folha;
  }

  @override
  Future<void> marcar(String jogoId, int volante, String chave) async {
    if (!online) throw const ErroApp('sem_conexao', 'Sem conexão.');
    if (erroAoMarcar case final erro?) throw erro;
    marcadas.add((jogoId, volante, chave));
    final jogos = [
      for (final jogo in folha.jogos)
        if (jogo.jogoId == jogoId) jogo.comStatus('registrado') else jogo,
    ];
    folha = folha.comProgresso(jogos);
  }
}
