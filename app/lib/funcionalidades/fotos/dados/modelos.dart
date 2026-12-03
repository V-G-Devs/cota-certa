import 'dart:typed_data';

/// Área retangular (frações 0..1) marcada sobre a imagem do bilhete para borrar o código de controle.
class AreaCodigo {
  const AreaCodigo({
    required this.x,
    required this.y,
    required this.largura,
    required this.altura,
  });

  final double x;
  final double y;
  final double largura;
  final double altura;

  bool get valida =>
      x >= 0 &&
      y >= 0 &&
      largura > 0 &&
      altura > 0 &&
      x <= 1 &&
      y <= 1 &&
      x + largura <= 1.001 &&
      y + altura <= 1.001;

  Map<String, dynamic> toJson() => {
    'x': x,
    'y': y,
    'largura': largura,
    'altura': altura,
  };

  factory AreaCodigo.fromJson(Map<String, dynamic> json) => AreaCodigo(
    x: (json['x'] as num).toDouble(),
    y: (json['y'] as num).toDouble(),
    largura: (json['largura'] as num).toDouble(),
    altura: (json['altura'] as num).toDouble(),
  );
}

/// Foto aguardando envio na fila local do navegador (D-13.9).
class FotoPendente {
  const FotoPendente({
    required this.id,
    required this.bolaoId,
    required this.bytes,
    required this.mime,
    required this.sha256,
    required this.jogoIds,
    required this.origem,
    required this.area,
    required this.criadaEm,
    this.estado = 'na_fila',
    this.erro,
    this.substituiId,
  });

  final String id;
  final String bolaoId;
  final Uint8List bytes;
  final String mime;
  final String sha256;
  final List<String> jogoIds;
  final String? origem;
  final AreaCodigo area;
  final DateTime criadaEm;
  final String estado; // 'na_fila' | 'enviando' | 'erro'
  final String? erro;
  final String? substituiId;

  FotoPendente copyWith({
    String? estado,
    String? erro,
    bool limparErro = false,
  }) => FotoPendente(
    id: id,
    bolaoId: bolaoId,
    bytes: bytes,
    mime: mime,
    sha256: sha256,
    jogoIds: jogoIds,
    origem: origem,
    area: area,
    criadaEm: criadaEm,
    estado: estado ?? this.estado,
    erro: limparErro ? null : (erro ?? this.erro),
    substituiId: substituiId,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'bolaoId': bolaoId,
    'bytes': bytes,
    'mime': mime,
    'sha256': sha256,
    'jogoIds': jogoIds,
    'origem': origem,
    'area': area.toJson(),
    'criadaEm': criadaEm.toUtc().toIso8601String(),
    'estado': estado,
    'erro': erro,
    'substituiId': substituiId,
  };

  factory FotoPendente.fromMap(Map<Object?, Object?> map) {
    final brutoBytes = map['bytes'];
    final bytes = brutoBytes is Uint8List
        ? brutoBytes
        : Uint8List.fromList((brutoBytes as List).cast<int>());
    final areaRaw = (map['area'] as Map).cast<String, dynamic>();
    return FotoPendente(
      id: map['id'] as String,
      bolaoId: map['bolaoId'] as String,
      bytes: bytes,
      mime: map['mime'] as String,
      sha256: map['sha256'] as String,
      jogoIds: (map['jogoIds'] as List).cast<String>(),
      origem: map['origem'] as String?,
      area: AreaCodigo.fromJson(areaRaw),
      criadaEm: DateTime.parse(map['criadaEm'] as String),
      estado: (map['estado'] as String?) ?? 'na_fila',
      erro: map['erro'] as String?,
      substituiId: map['substituiId'] as String?,
    );
  }
}

class JogoCobertura {
  const JogoCobertura({
    required this.jogoId,
    required this.ordem,
    required this.coberto,
  });

  final String jogoId;
  final int ordem;
  final bool coberto;

  factory JogoCobertura.fromJson(Map<String, dynamic> json) => JogoCobertura(
    jogoId: json['jogo_id'] as String,
    ordem: (json['ordem'] as num).toInt(),
    coberto: json['coberto'] as bool? ?? false,
  );
}

class FotoPublicada {
  const FotoPublicada({
    required this.bilheteId,
    required this.recebidoEm,
    required this.classificacao,
    required this.origem,
    required this.jogos,
    required this.caminhoPublico,
    required this.hashHex,
    required this.carimbo,
    this.caminhoOriginal,
  });

  final String bilheteId;
  final DateTime recebidoEm;
  final String classificacao; // 'no_prazo' | 'apos_limite' | 'apos_sorteio'
  final String? origem; // 'camera' | 'galeria' | null
  final List<int> jogos;
  final String caminhoPublico;
  final String? caminhoOriginal;
  final String hashHex;
  final String carimbo; // 'pendente' | 'carimbado' | 'erro'

  factory FotoPublicada.fromJson(Map<String, dynamic> json) => FotoPublicada(
    bilheteId: json['bilhete_id'] as String,
    recebidoEm: DateTime.parse(json['recebido_em'] as String),
    classificacao: json['classificacao'] as String,
    origem: json['origem'] as String?,
    jogos: ((json['jogos'] as List?) ?? const []).map((e) => (e as num).toInt()).toList(),
    caminhoPublico: json['caminho_publico'] as String,
    caminhoOriginal: json['caminho_original'] as String?,
    hashHex: json['hash_hex'] as String,
    carimbo: (json['carimbo'] as String?) ?? 'pendente',
  );
}

class Cobertura {
  const Cobertura({
    required this.jogosTotal,
    required this.jogosCobertos,
    required this.jogosSemFoto,
    required this.limiteRegistro,
    required this.sorteioPrevistoEm,
    required this.podeEnviar,
    required this.podeCobrar,
    required this.jogos,
    required this.fotos,
  });

  final int jogosTotal;
  final int jogosCobertos;
  final List<int> jogosSemFoto;
  final DateTime limiteRegistro;
  final DateTime sorteioPrevistoEm;
  final bool podeEnviar;
  final bool podeCobrar;
  final List<JogoCobertura> jogos;
  final List<FotoPublicada> fotos;

  factory Cobertura.fromJson(Map<String, dynamic> json) => Cobertura(
    jogosTotal: (json['jogos_total'] as num).toInt(),
    jogosCobertos: (json['jogos_cobertos'] as num).toInt(),
    jogosSemFoto: ((json['jogos_sem_foto'] as List?) ?? const [])
        .map((e) => (e as num).toInt())
        .toList(),
    limiteRegistro: DateTime.parse(json['limite_registro'] as String),
    sorteioPrevistoEm: json['sorteio_previsto_em'] != null
        ? DateTime.parse(json['sorteio_previsto_em'] as String)
        : DateTime.parse(json['limite_registro'] as String).add(const Duration(hours: 3)),
    podeEnviar: json['pode_enviar'] as bool? ?? false,
    podeCobrar: json['pode_cobrar'] as bool? ?? false,
    jogos: ((json['jogos'] as List?) ?? const [])
        .map((e) => JogoCobertura.fromJson((e as Map).cast<String, dynamic>()))
        .toList(),
    fotos: ((json['fotos'] as List?) ?? const [])
        .map((e) => FotoPublicada.fromJson((e as Map).cast<String, dynamic>()))
        .toList(),
  );
}

class ResultadoEnvio {
  const ResultadoEnvio({
    required this.bilheteId,
    required this.recebidoEm,
    required this.classificacao,
    required this.duplicado,
  });

  final String bilheteId;
  final DateTime recebidoEm;
  final String classificacao;
  final bool duplicado;

  factory ResultadoEnvio.fromJson(Map<String, dynamic> json) => ResultadoEnvio(
    bilheteId: json['bilhete_id'] as String,
    recebidoEm: DateTime.parse(json['recebido_em'] as String),
    classificacao: json['classificacao'] as String,
    duplicado: json['duplicado'] as bool? ?? false,
  );
}
