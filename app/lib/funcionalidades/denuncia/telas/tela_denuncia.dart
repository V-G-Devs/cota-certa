import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../dados/denuncia_repositorio.dart';
import '../estado/denuncia_providers.dart';

/// Tela X20 — Denunciar e acompanhar protocolo (`/bolao/:id/denuncia`).
/// A denúncia vai direto para a equipe do Cota Certa e nunca avisa o organizador.
class TelaDenuncia extends ConsumerStatefulWidget {
  const TelaDenuncia({super.key, required this.bolaoId, this.tipoInicial});

  final String bolaoId;
  final String? tipoInicial;

  @override
  ConsumerState<TelaDenuncia> createState() => _TelaDenunciaState();
}

class _TelaDenunciaState extends ConsumerState<TelaDenuncia> {
  static const _minimoRelato = 10;
  static const _maximoRelato = 2000;

  final _relatoCtrl = TextEditingController();
  late String _tipo;
  final _chave = const Uuid().v4();
  bool _enviando = false;
  String? _erro;
  ProtocoloDenuncia? _enviado;

  @override
  void initState() {
    super.initState();
    final inicial = widget.tipoInicial;
    final valido = tiposDenuncia.any((t) => t.codigo == inicial);
    _tipo = valido ? inicial! : 'denuncia_outro';
    _relatoCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _relatoCtrl.dispose();
    super.dispose();
  }

  String get _relatoLimpo => _relatoCtrl.text.trim();

  bool get _podeEnviar =>
      !_enviando &&
      _relatoLimpo.length >= _minimoRelato &&
      _relatoLimpo.length <= _maximoRelato;

  Future<void> _enviar() async {
    if (!_podeEnviar) return;
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      final protocolo = await ref
          .read(denunciaRepositorioProvider)
          .abrir(
            bolaoId: widget.bolaoId,
            tipo: _tipo,
            relato: _relatoLimpo,
            chave: _chave,
          );
      if (!mounted) return;
      setState(() => _enviado = protocolo);
      ref.invalidate(meusProtocolosProvider(widget.bolaoId));
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() => _erro = e.mensagem);
    } catch (_) {
      if (!mounted) return;
      setState(() => _erro = mensagemDoCodigo('erro_inesperado'));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final protocolosAsync = ref.watch(meusProtocolosProvider(widget.bolaoId));
    final tamanho = _relatoLimpo.length;
    final textoAjuda = tamanho < _minimoRelato
        ? 'Conte em pelo menos 10 letras.'
        : tamanho > _maximoRelato
        ? 'O relato pode ter até 2000 letras.'
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Denunciar'),
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go('/bolao/${widget.bolaoId}'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const FaixaAviso(
                    'Vai direto para a equipe do Cota Certa. O organizador não é avisado.',
                    tipo: TipoFaixa.info,
                  ),
                  if (_enviado != null) ...[
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Protocolo ${_enviado!.protocolo}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(_enviado!.estadoPublico),
                          ],
                        ),
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 20),
                    Text(
                      'O que aconteceu?',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final item in tiposDenuncia)
                          ChoiceChip(
                            label: Text(item.rotulo),
                            selected: _tipo == item.codigo,
                            onSelected: _enviando
                                ? null
                                : (selecionado) {
                                    if (selecionado) {
                                      setState(() => _tipo = item.codigo);
                                    }
                                  },
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('relato'),
                      controller: _relatoCtrl,
                      enabled: !_enviando,
                      maxLines: 5,
                      maxLength: _maximoRelato,
                      decoration: InputDecoration(
                        labelText: 'Conte o que aconteceu',
                        hintText: 'Descreva os fatos com clareza',
                        helperText: textoAjuda,
                      ),
                    ),
                    if (_erro != null) ...[
                      const SizedBox(height: 12),
                      FaixaAviso(_erro!, tipo: TipoFaixa.erro),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _podeEnviar ? _enviar : null,
                      child: Text(
                        _enviando ? 'Enviando...' : 'Enviar denúncia',
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  Text(
                    'Seus protocolos neste bolão',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  protocolosAsync.when(
                    loading: () => const Center(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(),
                      ),
                    ),
                    error: (e, _) => FaixaAviso(
                      e is ErroApp
                          ? e.mensagem
                          : mensagemDoCodigo('erro_inesperado'),
                      tipo: TipoFaixa.erro,
                      acao: TextButton(
                        onPressed: () => ref.invalidate(
                          meusProtocolosProvider(widget.bolaoId),
                        ),
                        child: const Text('Tentar de novo'),
                      ),
                    ),
                    data: (lista) {
                      if (lista.isEmpty) {
                        return const Text(
                          'Você ainda não enviou denúncias neste bolão.',
                          style: TextStyle(
                            color: CoresCotaCerta.textoSecundario,
                          ),
                        );
                      }
                      return Column(
                        children: [
                          for (final item in lista)
                            Card(
                              child: ListTile(
                                title: Text(item.protocolo),
                                subtitle: Text(
                                  '${rotuloTipoDenuncia(item.tipo)} · ${formatarDataHora(item.criadaEm)}',
                                ),
                                trailing: Text(
                                  item.estadoPublico,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
