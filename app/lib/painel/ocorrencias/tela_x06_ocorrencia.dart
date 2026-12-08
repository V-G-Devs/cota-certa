import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../funcionalidades/conta/estado/minha_conta.dart';
import '../../nucleo/componentes.dart';
import '../../nucleo/erros.dart';
import '../../nucleo/formatacao.dart';
import 'ocorrencias_providers.dart';

// Relatos são texto livre e podem incluir identificadores colados pelo autor.
final _identificadoresNoRelato = RegExp(
  r'[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}|'
  r'\b[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\b|'
  r'\b\d{3}\.?\d{3}\.?\d{3}-?\d{2}\b|'
  r'\b\d{2}\.?\d{3}\.?\d{3}/?\d{4}-?\d{2}\b|'
  r'(?:\+?55[ .-]?)?(?:\(?\d{2}\)?[ .-]?)?\d{4,5}[ .-]?\d{4}\b',
  caseSensitive: false,
);

class TelaX06Ocorrencia extends ConsumerStatefulWidget {
  const TelaX06Ocorrencia({
    super.key,
    required this.id,
    this.prioridadeInicial,
  });

  final String id;
  final String? prioridadeInicial;

  @override
  ConsumerState<TelaX06Ocorrencia> createState() => _TelaX06OcorrenciaState();
}

class _TelaX06OcorrenciaState extends ConsumerState<TelaX06Ocorrencia> {
  final _motivo = TextEditingController();
  final _nota = TextEditingController();
  Map<String, dynamic>? _ocorrencia;
  String? _motivoLeitura;
  String? _novoEstado;
  String? _prioridade;
  bool _assumir = false;
  bool _ocupado = false;
  String? _aviso;
  TipoFaixa _tipoAviso = TipoFaixa.erro;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pedirMotivo();
    });
  }

  @override
  void dispose() {
    _motivo.dispose();
    _nota.dispose();
    super.dispose();
  }

  Future<void> _pedirMotivo() async {
    var motivo = '';
    final informado = await showDialog<String>(
      context: context,
      builder: (dialogo) => StatefulBuilder(
        builder: (context, atualizar) {
          return AlertDialog(
            title: const Text('Por que você está abrindo?'),
            content: TextField(
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Motivo da leitura'),
              onChanged: (valor) => atualizar(() => motivo = valor.trim()),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogo),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: motivo.isEmpty
                    ? null
                    : () => Navigator.pop(dialogo, motivo),
                child: const Text('Abrir'),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || informado == null) return;
    _motivoLeitura = informado;
    setState(() {
      _ocupado = true;
      _aviso = null;
      _tipoAviso = TipoFaixa.erro;
    });
    try {
      await _ler();
    } catch (e) {
      if (mounted) {
        setState(
          () => _aviso = e is ErroApp
              ? e.mensagem
              : 'Não foi possível abrir a ocorrência.',
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _ler() async {
    final dados = await ref
        .read(painelOcorrenciasRepositorioProvider)
        .ler(widget.id, _motivoLeitura!);
    if (!mounted) return;
    final escolhas = transicoesOcorrencia(dados['estado'] as String);
    setState(() {
      _ocorrencia = dados;
      _novoEstado = escolhas.firstOrNull;
      _prioridade =
          dados['prioridade'] as String? ??
          widget.prioridadeInicial ??
          'normal';
    });
  }

  Future<void> _salvar() async {
    setState(() {
      _ocupado = true;
      _aviso = null;
      _tipoAviso = TipoFaixa.erro;
    });
    try {
      final repo = ref.read(painelOcorrenciasRepositorioProvider);
      final operador = _assumir
          ? await ref.read(minhaContaProvider.future)
          : null;
      if (!mounted) return;
      if (_assumir && operador == null) {
        setState(() => _aviso = 'Não foi possível identificar o operador.');
        return;
      }
      await repo.triar(
        id: widget.id,
        versao: _ocorrencia!['versao'] as int,
        estado: _novoEstado!,
        prioridade: _prioridade!,
        responsavelId: operador?.perfilId ?? _ocorrencia!['responsavel_id'] as String?,
        notaInterna: _nota.text.trim().isEmpty ? null : _nota.text.trim(),
        motivo: _motivo.text.trim(),
      );
      if (!mounted) return;
      ref.invalidate(filaOcorrenciasProvider);
      setState(() {
        _motivo.clear();
        _nota.clear();
        _assumir = false;
        _aviso = 'Triagem registrada.';
        _tipoAviso = TipoFaixa.sucesso;
        _ocorrencia = null;
      });
      await _ler();
    } on ErroApp catch (e) {
      if (!mounted) return;
      if (e.codigo != 'versao_desatualizada') {
        setState(() => _aviso = e.mensagem);
        return;
      }
      ref.invalidate(filaOcorrenciasProvider);
      setState(() => _ocorrencia = null);
      try {
        await _ler();
        if (mounted) {
          setState(
            () {
              _aviso = 'Outra pessoa mudou esta denúncia. Recarregamos.';
              _tipoAviso = TipoFaixa.alerta;
            },
          );
        }
      } catch (_) {
        if (mounted) {
          setState(
            () {
              _aviso = 'Outra pessoa mudou esta denúncia. Abra de novo.';
              _tipoAviso = TipoFaixa.alerta;
            },
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _aviso = 'Não foi possível atualizar a ocorrência.');
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dados = _ocorrencia;
    final estado = dados?['estado'] as String?;
    final transicoes = estado == null
        ? const <String>[]
        : transicoesOcorrencia(estado);
    final bolao = dados?['bolao'] as Map?;
    return Scaffold(
      appBar: AppBar(
        leading: const VoltarOuIr('/ocorrencias'),
        title: Text(dados?['protocolo'] as String? ?? 'Ocorrência'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // PGX-428: avisos em faixa colorida, não texto solto.
              if (_aviso case final aviso?) ...[
                FaixaAviso(aviso, tipo: _tipoAviso),
                const SizedBox(height: 12),
              ],
              if (_ocupado) const LinearProgressIndicator(),
              if (dados == null && !_ocupado)
                OutlinedButton(
                  onPressed: _pedirMotivo,
                  child: const Text('Abrir ocorrência'),
                ),
              if (dados != null) ...[
                Text(rotuloTipoOcorrencia(dados['tipo'] as String)),
                Text(estadosOcorrencia[estado] ?? 'Estado desconhecido'),
                if (bolao?['nome'] case final String nome) Text(nome),
                if (dados['relato'] case final String relato)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(relato.replaceAll(_identificadoresNoRelato, '[dado ocultado]')),
                  ),
                const Text('Suspensão: a decisão é registrada pela equipe técnica.'),
                // PGX-429: histórico do que já foi decidido.
                if (dados['decisoes'] case final List decisoes when decisoes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('Decisões anteriores', style: Theme.of(context).textTheme.titleMedium),
                  for (final d in decisoes.cast<Map>()) _Decisao(d),
                ],
              ],
              if (transicoes.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Novo estado'),
                DropdownButton<String>(
                  value: _novoEstado,
                  isExpanded: true,
                  onChanged: _ocupado
                      ? null
                      : (valor) => setState(() => _novoEstado = valor),
                  items: [
                    for (final codigo in transicoes)
                      DropdownMenuItem(
                        value: codigo,
                        child: Text(estadosOcorrencia[codigo]!),
                      ),
                  ],
                ),
                const Text('Prioridade'),
                DropdownButton<String>(
                  value: _prioridade,
                  isExpanded: true,
                  onChanged: _ocupado
                      ? null
                      : (valor) => setState(() => _prioridade = valor),
                  items: [
                    for (final prioridade in prioridadesOcorrencia.entries)
                      DropdownMenuItem(
                        value: prioridade.key,
                        child: Text(prioridade.value),
                      ),
                  ],
                ),
                CheckboxListTile(
                  value: _assumir,
                  onChanged: _ocupado
                      ? null
                      : (valor) => setState(() => _assumir = valor ?? false),
                  title: const Text('Assumir ocorrência'),
                  contentPadding: EdgeInsets.zero,
                ),
                TextField(
                  enabled: !_ocupado,
                  controller: _nota,
                  decoration: const InputDecoration(labelText: 'Nota interna'),
                ),
                const SizedBox(height: 12),
                TextField(
                  enabled: !_ocupado,
                  controller: _motivo,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Motivo da decisão',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _ocupado || _motivo.text.trim().isEmpty
                      ? null
                      : _salvar,
                  child: const Text('Salvar triagem'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Decisao extends StatelessWidget {
  const _Decisao(this.d);

  final Map d;

  @override
  Widget build(BuildContext context) {
    final quando = DateTime.tryParse(d['decidido_em'] as String? ?? '');
    final estado = estadosOcorrencia[d['estado_novo']] ?? d['estado_novo'] as String? ?? '';
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [if (quando != null) formatarData(quando), estado].join(' · '),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (d['motivo'] case final String motivo) Text('Motivo: $motivo'),
            if (d['nota_interna'] case final String nota) Text('Nota interna: $nota'),
          ],
        ),
      ),
    );
  }
}
