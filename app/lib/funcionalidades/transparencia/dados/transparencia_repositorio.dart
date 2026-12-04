import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../nucleo/supabase.dart';
import '../../fotos/estado/fotos_providers.dart';

class TransparenciaRepositorio {
  const TransparenciaRepositorio(this._ref);
  final Ref _ref;

  Future<Transparencia> ler(String bolaoId) => chamarRpc(
    _ref,
    'ler_transparencia',
    {'p_bolao_id': bolaoId},
    (resposta) => Transparencia.fromJson(resposta as Map<String, dynamic>),
  );

  Future<Historico> historico(String bolaoId, {int? antesSeq}) => chamarRpc(
    _ref,
    'ler_historico',
    {'p_bolao_id': bolaoId, 'p_antes_seq': ?antesSeq},
    (resposta) => Historico.fromJson(resposta as Map<String, dynamic>),
  );

  Future<String> urlFoto(String caminho) {
    final separador = caminho.indexOf('/');
    return _ref
        .read(evidenciasRepositorioProvider)
        .urlAssinada(
          caminho.substring(0, separador),
          caminho.substring(separador + 1),
        );
  }

  Future<bool> cobrarOrganizador(String bolaoId) =>
      _ref.read(evidenciasRepositorioProvider).cobrarOrganizador(bolaoId);
}

List<Map<String, dynamic>> objetos(Object? valor) =>
    (valor as List? ?? const []).cast<Map<String, dynamic>>();

class Transparencia {
  final Map<String, dynamic> alertas;
  final List<Map<String, dynamic>> linhaDoTempo;
  final List<FotoTransparencia> fotos;
  final Map<String, dynamic> caixa;
  final bool podeCobrarFotos;

  const Transparencia._(
    this.alertas,
    this.linhaDoTempo,
    this.fotos,
    this.caixa,
    this.podeCobrarFotos,
  );

  factory Transparencia.fromJson(Map<String, dynamic> json) => Transparencia._(
    json['alertas'] as Map<String, dynamic>? ?? const {},
    objetos(json['linha_do_tempo']),
    objetos(json['fotos']).map(FotoTransparencia.fromJson).toList(),
    json['caixa'] as Map<String, dynamic>? ?? const {},
    json['pode_cobrar_fotos'] == true,
  );
}

class FotoTransparencia {
  final String localizacao;
  final String hash;
  final DateTime recebidoEm;
  final String classificacao;
  final String? origem;
  final bool carimbada;

  const FotoTransparencia._(
    this.localizacao,
    this.hash,
    this.recebidoEm,
    this.classificacao,
    this.origem,
    this.carimbada,
  );

  factory FotoTransparencia.fromJson(Map<String, dynamic> json) {
    final bucket = json['redigido'] == true
        ? 'bilhetes-publicos'
        : 'bilhetes-originais';
    return FotoTransparencia._(
      '$bucket/${json['caminho']}',
      json['hash_hex'] as String? ?? '',
      DateTime.parse(json['recebido_em'] as String),
      json['classificacao'] as String,
      json['origem_captura'] as String?,
      json['carimbo'] == 'carimbado',
    );
  }
}

class Historico {
  final List<Map<String, dynamic>> eventos;
  final int? proximoAntesSeq;
  const Historico._(this.eventos, this.proximoAntesSeq);

  factory Historico.fromJson(Map<String, dynamic> json) =>
      Historico._(objetos(json['eventos']), json['proximo_antes_seq'] as int?);
}
