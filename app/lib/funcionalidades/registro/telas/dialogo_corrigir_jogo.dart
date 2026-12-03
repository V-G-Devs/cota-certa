import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/erros.dart';
import '../../../nucleo/idempotencia.dart';
import '../dados/modelos.dart';
import '../estado/registro_providers.dart';

class DialogoCorrigirJogo extends ConsumerStatefulWidget {
  const DialogoCorrigirJogo({
    super.key,
    required this.folha,
    required this.jogo,
  });
  final FolhaRegistro folha;
  final JogoFolha jogo;

  @override
  ConsumerState<DialogoCorrigirJogo> createState() =>
      _DialogoCorrigirJogoState();
}

class _DialogoCorrigirJogoState extends ConsumerState<DialogoCorrigirJogo> {
  late final _dezenas = TextEditingController(
    text: (widget.jogo.dezenasReais ?? widget.jogo.dezenas).join(' '),
  );
  final _motivo = TextEditingController();
  final _chaves = ChavesDeAcao();
  String? _erro;
  bool _ocupado = false;

  @override
  void dispose() {
    _dezenas.dispose();
    _motivo.dispose();
    super.dispose();
  }

  Future<void> _corrigir() async {
    final numeros = _dezenas.text
        .trim()
        .split(RegExp(r'[ ,;\s]+'))
        .map(int.tryParse)
        .toList();
    final motivo = _motivo.text.trim();
    if (numeros.length < 6 ||
        numeros.length > 15 ||
        numeros.any((n) => n == null || n < 1 || n > 60) ||
        numeros.toSet().length != numeros.length) {
      setState(
        () => _erro = 'Informe de 6 a 15 dezenas diferentes, de 01 a 60.',
      );
      return;
    }
    if (motivo.isEmpty) {
      setState(() => _erro = mensagemDoCodigo('motivo_obrigatorio'));
      return;
    }
    final dezenas = numeros.cast<int>()..sort();
    final acao = '${dezenas.join(',')}:$motivo';
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await ref
          .read(registroRepositorioProvider)
          .corrigir(
            widget.jogo.jogoId,
            dezenas,
            motivo,
            null,
            _chaves.para(acao),
          );
      if (mounted) {
        _chaves.concluir(acao);
        ref.invalidate(folhaProvider(widget.folha.bolaoId));
        Navigator.of(context).pop();
      }
    } on ErroApp catch (erro) {
      if (mounted) setState(() => _erro = erro.mensagem);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final exigeProva = widget.folha.estado == 'registrado';
    return AlertDialog(
      title: const Text('Jogo registrado errado'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (exigeProva)
            Text(mensagemDoCodigo('prova_obrigatoria'))
          else ...[
            TextField(
              controller: _dezenas,
              enabled: !_ocupado,
              decoration: const InputDecoration(
                labelText: 'Dezenas do bilhete',
              ),
            ),
            TextField(
              controller: _motivo,
              enabled: !_ocupado,
              maxLength: 500,
              decoration: const InputDecoration(labelText: 'Motivo'),
            ),
            if (_erro case final erro?) Text(erro),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _ocupado ? null : () => Navigator.of(context).pop(),
          child: const Text('Voltar'),
        ),
        if (exigeProva)
          TextButton(
            onPressed: () {
              final roteador = GoRouter.of(context);
              Navigator.of(context).pop();
              roteador.go('/bolao/${widget.folha.bolaoId}/fotos/capturar');
            },
            child: const Text('Ir para fotos dos bilhetes'),
          )
        else
          FilledButton(
            onPressed: _ocupado ? null : _corrigir,
            child: const Text('Confirmar correção'),
          ),
      ],
    );
  }
}
