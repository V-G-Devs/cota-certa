import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';
import '../dados/origem_captura.dart';
import '../dados/preparo_foto.dart';
import '../estado/fotos_providers.dart';
import 'marcador_area_codigo.dart';
import 'seletor_jogos_cobertos.dart';

/// PGX-455: fora da Web não há navegador nem aba.
String textoCameraNegada({bool web = kIsWeb}) =>
    'Libere a câmera nas configurações do ${web ? 'navegador' : 'aparelho'} ou escolha a foto da galeria.';

String textoManterAberto({bool web = kIsWeb}) =>
    '${web ? 'Mantenha esta aba aberta' : 'Mantenha o app aberto'} até enviar. '
    'Vale o horário em que a foto chega ao servidor.';

/// Tela F03 — Foto do bilhete (`/bolao/:id/fotos/capturar`).
/// Apenas organizador e co-organizador podem enviar; participantes são redirecionados para F04.
class TelaCapturaFoto extends ConsumerWidget {
  const TelaCapturaFoto({super.key, required this.bolaoId});

  final String bolaoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coberturaAsync = ref.watch(coberturaProvider(bolaoId));
    return Scaffold(
      appBar: AppBar(
        // PGX-439: sem este botão, a única saída era o voltar do sistema.
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/bolao/$bolaoId'),
        ),
        title: const Text('Fotos dos bilhetes'),
      ),
      body: coberturaAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (erro, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(erro.toString()),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => ref.invalidate(coberturaProvider(bolaoId)),
                  child: const Text('Tentar de novo'),
                ),
              ],
            ),
          ),
        ),
        data: (cobertura) {
          if (!cobertura.podeEnviar) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) {
                context.pushReplacement('/bolao/$bolaoId/transparencia');
              }
            });
            return const SizedBox.shrink();
          }
          return _ConteudoCapturaFoto(bolaoId: bolaoId, cobertura: cobertura);
        },
      ),
    );
  }
}

class _ConteudoCapturaFoto extends ConsumerStatefulWidget {
  const _ConteudoCapturaFoto({required this.bolaoId, required this.cobertura});

  final String bolaoId;
  final Cobertura cobertura;

  @override
  ConsumerState<_ConteudoCapturaFoto> createState() => _ConteudoCapturaFotoState();
}

class _ConteudoCapturaFotoState extends ConsumerState<_ConteudoCapturaFoto> {
  Uint8List? _bytesSelecionados;
  String _mimeSelecionado = 'image/jpeg';
  String? _origemSelecionada;
  AreaCodigo? _areaMarcada;
  List<String> _jogosSelecionados = const [];
  String? _erroCaptura;
  bool _enviando = false;

  Future<void> _selecionar(ImageSource fonte) async {
    setState(() => _erroCaptura = null);
    final abertoEm = ref.read(relogioFotosProvider)();
    final picker = ref.read(seletorImagemProvider);
    try {
      final arquivo = await picker.pickImage(source: fonte);
      if (arquivo == null || !mounted) return;
      final FotoPreparada foto;
      try {
        // Formato pelos bytes: HEIC vira JPEG e foto acima de 8 MP é
        // reduzida no navegador antes de ir para a fila.
        foto = await prepararFoto(
          await arquivo.readAsBytes(),
          ref.read(conversorImagemProvider),
        );
      } on ErroApp catch (e) {
        if (!mounted) return;
        setState(() {
          _bytesSelecionados = null;
          _erroCaptura = e.mensagem;
        });
        return;
      }
      DateTime? ultimaMod;
      try {
        ultimaMod = await arquivo.lastModified();
      } on Exception {
        ultimaMod = null;
      }
      if (!mounted) return;
      setState(() {
        _bytesSelecionados = foto.bytes;
        _mimeSelecionado = foto.mime;
        _origemSelecionada = origemCaptura(
          viaCamera: fonte == ImageSource.camera,
          abertoEm: abertoEm,
          ultimaModificacao: ultimaMod,
        );
        _areaMarcada = null;
        _jogosSelecionados = const [];
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      if (e.code == 'camera_access_denied' || e.code == 'photo_access_denied') {
        setState(
          () => _erroCaptura = textoCameraNegada(),
        );
      } else {
        setState(() => _erroCaptura = 'Não foi possível abrir a imagem. Tente de novo.');
      }
    }
  }

  Future<void> _enviarFoto() async {
    final bytes = _bytesSelecionados;
    final area = _areaMarcada;
    if (bytes == null || area == null || !area.valida || _jogosSelecionados.isEmpty) {
      return;
    }
    setState(() => _enviando = true);
    try {
      final foto = FotoPendente(
        id: const Uuid().v4(),
        bolaoId: widget.bolaoId,
        bytes: bytes,
        mime: _mimeSelecionado,
        sha256: sha256Hex(bytes),
        jogoIds: _jogosSelecionados,
        origem: _origemSelecionada,
        area: area,
        criadaEm: ref.read(relogioFotosProvider)(),
      );
      await ref.read(envioFotosProvider(widget.bolaoId).notifier).adicionar(foto);
      if (!mounted) return;
      setState(() {
        _bytesSelecionados = null;
        _areaMarcada = null;
        _jogosSelecionados = const [];
      });
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  String _textoLimite(DateTime agora, DateTime limite) {
    final base = formatarDataHora(limite);
    final restante = limite.difference(agora);
    if (restante.isNegative || restante.inMinutes == 0) {
      return base;
    }
    final horas = restante.inHours;
    final minutos = restante.inMinutes % 60;
    if (horas > 0) {
      return '$base · faltam ${horas}h${minutos.toString().padLeft(2, '0')}';
    }
    return '$base · faltam ${minutos}min';
  }

  String _rotuloOrigem(String? origem) {
    if (origem == 'camera') return 'câmera';
    if (origem == 'galeria') return 'galeria';
    return 'não informada';
  }

  String _rotuloClassificacao(String classificacao) {
    switch (classificacao) {
      case 'apos_limite':
        return 'depois do encerramento';
      case 'apos_sorteio':
        return 'depois do sorteio';
      default:
        return 'no prazo';
    }
  }

  Color _corClassificacao(String classificacao) {
    switch (classificacao) {
      case 'apos_limite':
        return CoresCotaCerta.ouro;
      case 'apos_sorteio':
        return CoresCotaCerta.vermelho;
      default:
        return CoresCotaCerta.esmeralda;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cobertura = widget.cobertura;
    final fila = ref.watch(envioFotosProvider(widget.bolaoId));
    final agora = ref.watch(relogioFotosProvider)();
    final aposSorteio = !agora.isBefore(cobertura.sorteioPrevistoEm);
    final aposLimite = !aposSorteio && agora.isAfter(cobertura.limiteRegistro);
    final podeConfirmarEnvio =
        !_enviando &&
        _bytesSelecionados != null &&
        _areaMarcada != null &&
        _areaMarcada!.valida &&
        _jogosSelecionados.isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Jogos com foto: ${cobertura.jogosCobertos} de ${cobertura.jogosTotal}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  _textoLimite(agora, cobertura.limiteRegistro),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: CoresCotaCerta.textoSecundario,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (fila.isNotEmpty) ...[
          _AvisoFixo(
            corFundo: CoresCotaCerta.ouro.withValues(alpha: 0.2),
            corBorda: CoresCotaCerta.ouro,
            texto: textoManterAberto(),
          ),
          const SizedBox(height: 12),
        ],
        if (aposSorteio) ...[
          _AvisoFixo(
            corFundo: CoresCotaCerta.vermelho.withValues(alpha: 0.12),
            corBorda: CoresCotaCerta.vermelho,
            texto: 'Fotos enviadas agora recebem selo vermelho permanente.',
          ),
          const SizedBox(height: 12),
        ] else if (aposLimite) ...[
          _AvisoFixo(
            corFundo: CoresCotaCerta.ouro.withValues(alpha: 0.2),
            corBorda: CoresCotaCerta.ouro,
            texto: 'Fotos enviadas agora recebem selo amarelo: depois do encerramento.',
          ),
          const SizedBox(height: 12),
        ],
        Text(
          'Enquadre o bilhete inteiro, com o código visível',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: () => _selecionar(ImageSource.camera),
                child: const Text('Tirar foto'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _selecionar(ImageSource.gallery),
                child: const Text('Escolher da galeria'),
              ),
            ),
          ],
        ),
        if (_erroCaptura case final erro?) ...[
          const SizedBox(height: 12),
          _AvisoFixo(
            corFundo: CoresCotaCerta.vermelho.withValues(alpha: 0.12),
            corBorda: CoresCotaCerta.vermelho,
            texto: erro,
          ),
        ],
        if (_bytesSelecionados case final bytes?) ...[
          const SizedBox(height: 20),
          Text(
            'Marque o código de controle para borrar',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          MarcadorAreaCodigo(
            bytes: bytes,
            area: _areaMarcada,
            onChanged: (area) => setState(() => _areaMarcada = area),
          ),
          const SizedBox(height: 16),
          SeletorJogosCobertos(
            jogos: cobertura.jogos,
            selecionados: _jogosSelecionados,
            onChanged: (ids) => setState(() => _jogosSelecionados = ids),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: podeConfirmarEnvio ? _enviarFoto : null,
            child: Text(_enviando ? 'Enviando...' : 'Enviar foto'),
          ),
        ],
        if (fila.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Na fila de envio (${fila.length})', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final item in fila)
            Card(
              child: ListTile(
                title: Text('Origem: ${_rotuloOrigem(item.origem)} · ${plural(item.jogoIds.length, 'jogo', 'jogos')}'),
                subtitle: Text(item.erro ?? (item.estado == 'enviando' ? 'Enviando...' : 'Aguardando conexão')),
                trailing: item.estado == 'na_fila'
                    ? TextButton(
                        onPressed: () => ref
                            .read(envioFotosProvider(widget.bolaoId).notifier)
                            .enviarPendentes(),
                        child: const Text('Reenviar'),
                      )
                    : item.estado == 'erro'
                    ? Wrap(
                        children: [
                          TextButton(
                            onPressed: () => ref
                                .read(envioFotosProvider(widget.bolaoId).notifier)
                                .reenviar(item.id),
                            child: const Text('Reenviar'),
                          ),
                          TextButton(
                            onPressed: () => ref
                                .read(envioFotosProvider(widget.bolaoId).notifier)
                                .descartar(item.id),
                            child: const Text('Descartar'),
                          ),
                        ],
                      )
                    : null,
              ),
            ),
        ],
        if (cobertura.fotos.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Fotos enviadas', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final foto in cobertura.fotos)
            Card(
              child: ListTile(
                title: Text('Jogos: ${foto.jogos.join(', ')}'),
                subtitle: Text(
                  'Origem: ${_rotuloOrigem(foto.origem)} · ${formatarDataHora(foto.recebidoEm)}',
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _corClassificacao(foto.classificacao).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(_rotuloClassificacao(foto.classificacao)),
                ),
              ),
            ),
        ],
        const SizedBox(height: 24),
        OutlinedButton(
          onPressed: () => context.go('/bolao/${widget.bolaoId}/transparencia'),
          child: const Text('Concluir'),
        ),
        ],
      ),
    );
  }
}

class _AvisoFixo extends StatelessWidget {
  const _AvisoFixo({
    required this.corFundo,
    required this.corBorda,
    required this.texto,
  });

  final Color corFundo;
  final Color corBorda;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: corFundo,
        border: Border.all(color: corBorda),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(texto),
    );
  }
}
