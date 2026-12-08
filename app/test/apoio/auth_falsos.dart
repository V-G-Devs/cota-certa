// Falsos do login: repositório de autenticação, captcha e repositório de conta.
import 'package:cota_certa/funcionalidades/auth/dados/autenticacao_repositorio.dart';
import 'package:cota_certa/funcionalidades/auth/dados/captcha.dart';
import 'package:cota_certa/funcionalidades/conta/dados/conta_repositorio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_teste.dart';

class RepoAuthFalso implements AutenticacaoRepositorio {
  RepoAuthFalso({this.erroNoEnvio, this.erroNaConfirmacao, this.atrasoNaConfirmacao});
  Object? erroNoEnvio;
  Object? erroNaConfirmacao;

  /// Simula a rede: a tela redesenha (campo desabilitado) antes da resposta.
  Duration? atrasoNaConfirmacao;
  final enviados = <(String, String, OtpChannel)>[];
  final confirmados = <(String, String)>[];
  int saidas = 0;

  @override
  Future<void> enviarCodigo({required String telefoneE164, required String captchaToken, OtpChannel canal = OtpChannel.sms}) async {
    enviados.add((telefoneE164, captchaToken, canal));
    final e = erroNoEnvio;
    if (e != null) throw e;
  }

  @override
  Future<Session?> confirmarCodigo({required String telefoneE164, required String codigo}) async {
    confirmados.add((telefoneE164, codigo));
    final atraso = atrasoNaConfirmacao;
    if (atraso != null) await Future<void>.delayed(atraso);
    final e = erroNaConfirmacao;
    if (e != null) throw e;
    return sessaoDeTeste();
  }

  /// Como o GoTrue: a sessão local some antes da rede; [erroAoSair] simula a rede falhando.
  Object? erroAoSair;

  @override
  Future<void> sair() async {
    saidas++;
    final e = erroAoSair;
    if (e != null) throw e;
  }
}

/// Captcha falso: [resolveCom] não nulo resolve logo depois de montar; [resolver] resolve na hora.
class CaptchaFalso implements Captcha {
  CaptchaFalso({this.resolveCom});
  final String? resolveCom;
  void Function(String)? _aoResolver;
  int reinicios = 0;

  void resolver(String token) => _aoResolver?.call(token);

  @override
  Widget construir({required void Function(String token) aoResolver, VoidCallback? aoExpirar}) {
    _aoResolver = aoResolver;
    final r = resolveCom;
    if (r != null) WidgetsBinding.instance.addPostFrameCallback((_) => aoResolver(r));
    return const SizedBox(key: Key('captcha'), height: 65, width: 300);
  }

  @override
  void reiniciar() => reinicios++;
}

/// ContaRepositorio que responde por nome de RPC (para documentos e recursos do login).
ContaRepositorio contaRepositorioFalso({bool whatsapp = false}) => ContaRepositorio((nome, params) async {
      switch (nome) {
        case 'ler_recursos_login':
          return {'otp_whatsapp': whatsapp};
        case 'ler_documentos_vigentes':
          return [
            {'tipo': 'termos_uso', 'versao': 1, 'titulo': 'Termos de uso', 'conteudo': 'Texto dos termos.', 'aceito': false},
            {
              'tipo': 'politica_privacidade',
              'versao': 1,
              'titulo': 'Política de privacidade',
              'conteudo': 'Texto da política.',
              'aceito': false,
            },
          ];
      }
      throw StateError('RPC inesperada no teste: $nome');
    });

/// Banco falso da conta: estado da conta que muda com as RPCs, documentos por versão, chamadas
/// gravadas e erros por RPC (removidos ao disparar).
class ContaFalsa {
  ContaFalsa({
    this.versaoTermos = 1,
    this.aceitoEm,
    this.nome = 'Bruno Lima',
    this.nomeCurto = 'Bruno L.',
    this.pedido,
    this.jaAceitou = false,
    this.aceitesPendentes = true,
    this.revisao = 3,
  });
  int versaoTermos;
  String? aceitoEm;
  String? nome;
  String? nomeCurto;
  Map<String, dynamic>? pedido;
  bool jaAceitou;
  bool aceitesPendentes;
  int revisao;

  /// false simula atraso: o aceite grava mas a conta ainda não mostra.
  bool aceiteAparece = true;
  final chamadas = <(String, Map<String, dynamic>)>[];
  final erros = <String, Object>{};

  List<Map<String, dynamic>> get documentos => [
        {
          'tipo': 'politica_privacidade',
          'versao': 1,
          'titulo': 'Política de privacidade',
          'conteudo': 'Texto da política.',
          'aceito': aceitoEm != null,
          'aceito_em': aceitoEm,
        },
        {
          'tipo': 'termos_uso',
          'versao': versaoTermos,
          'titulo': 'Termos de uso',
          'conteudo': 'Texto dos termos v$versaoTermos.',
          'aceito': aceitoEm != null,
          'aceito_em': aceitoEm,
        },
      ];

  Map<String, dynamic> get conta => {
        'perfil_id': 'p1',
        'nome': nome,
        'nome_curto': nome == null ? null : nomeCurto,
        'telefone': '+5569999990002',
        'revisao': revisao,
        'status': 'ativo',
        'aceites_pendentes': aceitesPendentes,
        'ja_aceitou': jaAceitou,
        'pedido_privacidade': pedido,
      };

  Iterable<Map<String, dynamic>> chamadasDe(String nome) => chamadas.where((c) => c.$1 == nome).map((c) => c.$2);

  ContaRepositorio get repositorio => ContaRepositorio((rpc, params) async {
        chamadas.add((rpc, params));
        final e = erros.remove(rpc);
        if (e != null) throw e;
        switch (rpc) {
          case 'ler_documentos_vigentes':
            return documentos;
          case 'ler_recursos_login':
            return {'otp_whatsapp': false};
          case 'ler_minha_conta':
            return conta;
          case 'atualizar_perfil':
            nome = params['p_nome'] as String;
            nomeCurto = (params['p_nome_curto'] as String?) ?? nomeCurto;
            revisao++;
            return conta;
          case 'registrar_aceites_conta':
            if (!aceiteAparece) return {'aceites': []};
            jaAceitou = true;
            aceitesPendentes = false;
            aceitoEm = '2026-12-26T13:00:00Z';
            return {'aceites': []};
        }
        throw StateError('RPC inesperada no teste: $rpc');
      });
}
