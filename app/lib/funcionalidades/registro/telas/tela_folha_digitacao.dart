import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/idempotencia.dart';
import '../dados/modelos.dart';
import '../estado/registro_providers.dart';
import 'abas_folha.dart';

class TelaFolhaDigitacao extends ConsumerStatefulWidget {
  const TelaFolhaDigitacao({
    super.key,
    required this.bolaoId,
    this.ordemInicial,
  });
  final String bolaoId;
  final int? ordemInicial;

  @override
  ConsumerState<TelaFolhaDigitacao> createState() => _TelaFolhaDigitacaoState();
}

class _TelaFolhaDigitacaoState extends ConsumerState<TelaFolhaDigitacao> {
  final _tts = FlutterTts();
  final _chaves = ChavesDeAcao();
  int? _indice;
  bool _alertaTela = false;
  bool _marcando = false;
  bool _wakelock = false;

  @override
  void initState() {
    super.initState();
    unawaited(_manterTela());
  }

  Future<void> _manterTela() async {
    try {
      await WakelockPlus.enable();
      _wakelock = true;
      if (!mounted) await _liberarTela();
    } catch (_) {
      if (mounted) setState(() => _alertaTela = true);
    }
  }

  Future<void> _liberarTela() async {
    try {
      if (_wakelock) await WakelockPlus.disable();
    } catch (_) {
      // Navegadores podem liberar o bloqueio ao ocultar a aba.
    }
  }

  Future<void> _pararDitado() async {
    try {
      await _tts.stop();
    } catch (_) {
      // O dispositivo pode não ter um serviço de voz.
    }
  }

  @override
  void dispose() {
    unawaited(_liberarTela());
    unawaited(_pararDitado());
    super.dispose();
  }

  void _avisar(String texto, {SnackBarAction? acao}) {
    if (!mounted) return;
    final avisos = ScaffoldMessenger.of(context);
    avisos.hideCurrentSnackBar();
    avisos.showSnackBar(SnackBar(content: Text(texto), action: acao));
  }

  Future<void> _ditar(List<int> dezenas) async {
    try {
      await _tts.setLanguage('pt-BR');
      await _tts.speak(dezenas.map(numeroNaFolha).join(', '));
    } catch (_) {
      _avisar('A leitura em voz alta não está disponível neste dispositivo.');
    }
  }

  Future<void> _copiar(List<int> dezenas) async {
    try {
      await Clipboard.setData(
        ClipboardData(text: dezenas.map(numeroNaFolha).join(' ')),
      );
      _avisar('Números copiados');
    } catch (_) {
      _avisar('Não foi possível copiar os números.');
    }
  }

  Future<void> _desfazer(JogoFolha jogo) async {
    final prov = folhaProvider(widget.bolaoId);
    final acao = 'desfazer:${jogo.jogoId}';
    try {
      await ref.read(prov.notifier).sincronizar();
      if (!mounted) return;
      final folha = ref.read(prov).value;
      if (folha == null || folha.offline || folha.pendentes > 0) {
        _avisar('Aguarde o envio da marcação para desfazer.');
        return;
      }
      await ref
          .read(registroRepositorioProvider)
          .corrigir(jogo.jogoId, null, 'Desfazer', null, _chaves.para(acao));
      if (mounted) {
        _chaves.concluir(acao);
        ref.invalidate(prov);
      }
    } catch (erro) {
      _avisar(
        erro is ErroApp ? erro.mensagem : mensagemDoCodigo('erro_inesperado'),
      );
    }
  }

  Future<void> _marcar(JogoFolha jogo, int indice, int total) async {
    setState(() => _marcando = true);
    try {
      await ref
          .read(folhaProvider(widget.bolaoId).notifier)
          .marcar(jogo.jogoId, jogo.volante);
      if (!mounted) return;
      _avisar(
        'Jogo ${jogo.ordem} registrado',
        acao: SnackBarAction(
          label: 'Desfazer',
          onPressed: () => _desfazer(jogo),
        ),
      );
      setState(() => _indice = indice < total - 1 ? indice + 1 : indice);
    } catch (erro) {
      _avisar(
        erro is ErroApp
            ? erro.mensagem
            : 'Não foi possível guardar a marcação.',
      );
    } finally {
      if (mounted) setState(() => _marcando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final folha = ref.watch(folhaProvider(widget.bolaoId)).value;
    int? ordem = widget.ordemInicial;
    if (folha != null && folha.jogos.isNotEmpty) {
      ordem = folha.jogos[_indice ?? indiceJogoNaFolha(folha, ordem)].ordem;
    }
    return PaginaFolha(
      bolaoId: widget.bolaoId,
      aba: AbaFolha.digitacao,
      ordem: ordem,
      conteudo: (folha) {
        if (folha.jogos.isEmpty) return const [Text('A folha não tem jogos.')];
        final indice = _indice ?? indiceJogoNaFolha(folha, widget.ordemInicial);
        final jogo = folha.jogos[indice];
        return [
          Text(
            'Jogo ${numeroNaFolha(jogo.ordem)} de ${folha.totalJogos}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          if (_alertaTela) const Text('Ajuste o tempo de tela para não apagar'),
          const SizedBox(height: 18),
          Center(
            child: SizedBox(
              width: 240,
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final dezena in jogo.dezenas)
                    BolaFolha(dezena, tamanho: 72),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () => _ditar(jogo.dezenas),
                icon: const Icon(Icons.volume_up_outlined),
                label: const Text('Ler em voz alta'),
              ),
              OutlinedButton.icon(
                onPressed: () => _copiar(jogo.dezenas),
                icon: const Icon(Icons.copy),
                label: const Text('Copiar números'),
              ),
            ],
          ),
          if (folha.podeEditar && folha.estado == 'montado')
            FilledButton(
              onPressed: _marcando || jogo.registrado
                  ? null
                  : () => _marcar(jogo, indice, folha.jogos.length),
              child: const Text('Registrei este jogo'),
            ),
          NavegarJogoFolha(
            anterior: indice > 0
                ? () => setState(() => _indice = indice - 1)
                : null,
            proximo: indice < folha.jogos.length - 1
                ? () => setState(() => _indice = indice + 1)
                : null,
          ),
        ];
      },
    );
  }
}
