import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../dados/modelos.dart';
import '../estado/criar_bolao_provider.dart';
import 'estrutura_passo.dart';
import 'pix_teste_folha.dart';

const tiposChavePix = <(String, String)>[
  ('cpf', 'CPF'),
  ('cnpj', 'CNPJ'),
  ('celular', 'Celular'),
  ('email', 'E-mail'),
  ('aleatoria', 'Chave aleatória'),
];

String _dois(int n) => n.toString().padLeft(2, '0');

/// `dd/MM/aaaa` + `HH:mm` no horário de Brasília (UTC−3) → instante UTC. Nulo se inválido.
DateTime? instanteDeBrasilia(String data, String hora) {
  final d = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(data.trim());
  final h = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hora.trim());
  if (d == null || h == null) return null;
  final (dia, mes, ano) = (int.parse(d.group(1)!), int.parse(d.group(2)!), int.parse(d.group(3)!));
  final (hh, mm) = (int.parse(h.group(1)!), int.parse(h.group(2)!));
  if (mes < 1 || mes > 12 || dia < 1 || hh > 23 || mm > 59) return null;
  final local = DateTime.utc(ano, mes, dia, hh, mm);
  if (local.day != dia) return null; // 31/02 etc.
  return local.add(const Duration(hours: 3));
}

/// B03: modo Simples, chave Pix e nome do recebedor, fechamento, Pix de teste.
class B03PagamentoTela extends ConsumerStatefulWidget {
  const B03PagamentoTela({super.key, required this.rascunhoId});
  final String rascunhoId;

  @override
  ConsumerState<B03PagamentoTela> createState() => _B03PagamentoTelaState();
}

class _B03PagamentoTelaState extends ConsumerState<B03PagamentoTela> {
  final _chave = TextEditingController();
  final _nome = TextEditingController();
  final _data = TextEditingController();
  final _hora = TextEditingController();
  String _tipo = 'cpf';
  bool _preenchido = false;
  bool _salvando = false;
  String? _erro;

  @override
  void dispose() {
    for (final c in [_chave, _nome, _data, _hora]) {
      c.dispose();
    }
    super.dispose();
  }

  void _preencher(RascunhoBolao r) {
    if (_preenchido) return;
    _preenchido = true;
    _tipo = r.chavePix?.tipo ?? 'cpf';
    _nome.text = r.chavePix?.nomeRecebedor ?? '';
    final sp = r.fechaEm.subtract(const Duration(hours: 3));
    _data.text = '${_dois(sp.day)}/${_dois(sp.month)}/${sp.year}';
    _hora.text = '${_dois(sp.hour)}:${_dois(sp.minute)}';
  }

  DateTime? get _fecha => instanteDeBrasilia(_data.text, _hora.text);

  bool _chaveCompleta(RascunhoBolao r) =>
      _chave.text.trim().isNotEmpty ? _nome.text.trim().length >= 2 : r.chavePix != null;

  Map<String, Object?> _campos(RascunhoBolao r) => {
        'modo_pix': 'simples',
        'fecha_em': _fecha!.toIso8601String(),
        if (_chave.text.trim().isNotEmpty) ...{
          'chave_pix_tipo': _tipo,
          'chave_pix': _chave.text.trim(),
          'nome_recebedor': _nome.text.trim(),
        } else if (r.chavePix != null && _nome.text.trim() != r.chavePix!.nomeRecebedor)
          'nome_recebedor': _nome.text.trim(),
      };

  Future<bool> _salvar(RascunhoBolao r) async {
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      await ref.read(criarBolaoProvider(widget.rascunhoId).notifier).editar(_campos(r));
      return true;
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
      return false;
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _continuar(RascunhoBolao r) async {
    if (await _salvar(r) && mounted) context.go('/bolao/novo/combinados?rascunho=${widget.rascunhoId}');
  }

  Future<void> _pixTeste(RascunhoBolao r) async {
    if (_chave.text.trim().isNotEmpty && !await _salvar(r)) return;
    setState(() {
      _salvando = true;
      _erro = null;
    });
    final PixTeste pix;
    try {
      pix = await ref.read(criarBolaoRepositorioProvider).gerarPixTeste(widget.rascunhoId);
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
      return;
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
    if (mounted) await PixTesteFolha.mostrar(context, pix);
  }

  @override
  Widget build(BuildContext context) => ComRascunho(
        bolaoId: widget.rascunhoId,
        construir: (r) {
          _preencher(r);
          return _formulario(r);
        },
      );

  Widget _formulario(RascunhoBolao r) {
    final fecha = _fecha;
    final pode = fecha != null && _chaveCompleta(r);
    final horasConciliacao = r.regras.conciliacao.inMinutes % 60 == 0
        ? '${r.regras.conciliacao.inHours}h'
        : '${r.regras.conciliacao.inMinutes} min';
    final selo = fecha == null ? null : formatarDataHora(fecha.add(r.regras.selo)).split(' ').last;

    return EstruturaPasso(
      passo: 3,
      titulo: 'Como a galera vai te pagar',
      voltarPara: '/bolao/novo/cotas?rascunho=${widget.rascunhoId}',
      botao: BotaoPasso(
        chave: const Key('b03-continuar'),
        rotulo: 'Continuar',
        salvando: _salvando,
        aoTocar: pode ? () => _continuar(r) : null,
      ),
      filhos: [
        const FaixaAviso(
          'O dinheiro vai direto para você por Pix. O Cota Certa não toca no dinheiro.',
        ),
        const SizedBox(height: 12),
        if (_erro != null) ...[FaixaAviso(_erro!, tipo: TipoFaixa.erro), const SizedBox(height: 12)],
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: CoresCotaCerta.papel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: CoresCotaCerta.esmeralda, width: 1.5),
          ),
          child: const Row(
            children: [
              Icon(Icons.radio_button_checked, color: CoresCotaCerta.esmeralda),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Simples', style: TextStyle(fontWeight: FontWeight.w700)),
                    Text('Padrão para a Virada, sem taxa'),
                    Text(
                      'Pix na sua chave. Você confirma cada pagamento com um toque.',
                      style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const RotuloSecao('Sua chave Pix'),
        if (r.chavePix != null) ...[
          Text('Chave atual: ${r.chavePix!.mascara}', style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text(
            'Para trocar, escolha o tipo e digite a nova chave.',
            style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
          ),
          const SizedBox(height: 8),
        ],
        DropdownButtonFormField<String>(
          key: const Key('b03-tipo'),
          initialValue: _tipo,
          decoration: const InputDecoration(labelText: 'Tipo da chave'),
          items: [for (final (v, rotulo) in tiposChavePix) DropdownMenuItem(value: v, child: Text(rotulo))],
          onChanged: (v) => setState(() => _tipo = v ?? _tipo),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('b03-chave'),
          controller: _chave,
          autocorrect: false,
          decoration: InputDecoration(labelText: r.chavePix == null ? 'Chave Pix' : 'Nova chave Pix (opcional)'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('b03-nome-recebedor'),
          controller: _nome,
          maxLength: 60,
          decoration: const InputDecoration(labelText: 'Nome de quem recebe (como aparece no banco)'),
          onChanged: (_) => setState(() {}),
        ),
        const FaixaAviso('A chave fica travada no bolão. Se ela mudar, todos são avisados.', tipo: TipoFaixa.alerta),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('b03-pix-teste'),
          onPressed: _salvando || !_chaveCompleta(r) ? null : () => _pixTeste(r),
          icon: const Icon(Icons.qr_code_2, size: 18),
          label: const Text('Fazer Pix de teste de R\$ 0,01'),
        ),
        const RotuloSecao('Fechamento das reservas'),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                key: const Key('b03-fechamento-data'),
                controller: _data,
                keyboardType: TextInputType.datetime,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9/]'))],
                decoration: const InputDecoration(labelText: 'Dia (dd/mm/aaaa)'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: TextField(
                key: const Key('b03-fechamento-hora'),
                controller: _hora,
                keyboardType: TextInputType.datetime,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9:]'))],
                decoration: const InputDecoration(labelText: 'Hora'),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Sugerido ${formatarDataHora(r.regras.fechamentoPadrao)} · até ${formatarDataHora(r.regras.fechamentoMaximo)}',
          style: const TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
        ),
        if (fecha == null) ...[
          const SizedBox(height: 8),
          FaixaAviso(mensagemDoCodigo('campo_invalido'), tipo: TipoFaixa.erro),
        ],
        const SizedBox(height: 12),
        Text(
          'Depois do fechamento você tem $horasConciliacao para marcar quem pagou. '
          'O que não estiver confirmado fica de fora.',
        ),
        if (selo != null) ...[
          const SizedBox(height: 4),
          Text('Selo automático às $selo', style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ],
    );
  }
}
