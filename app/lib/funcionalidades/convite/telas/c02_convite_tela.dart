import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/relogio.dart';
import '../../../nucleo/tema.dart';
import '../estado/convite_providers.dart';
import 'c04_restrito_tela.dart';

/// "Fecha em 4 dias e 8 h" / "Fecha em 3 h e 20 min" / "Fecha em instantes".
String contagemRegressiva(DateTime agora, DateTime fechaEm) {
  final falta = fechaEm.difference(agora);
  if (falta.inMinutes < 1) return 'Fecha em instantes';
  final dias = falta.inDays;
  final horas = falta.inHours % 24;
  final minutos = falta.inMinutes % 60;
  if (dias > 0) return 'Fecha em $dias ${dias == 1 ? 'dia' : 'dias'}${horas > 0 ? ' e $horas h' : ''}';
  if (falta.inHours > 0) return 'Fecha em ${falta.inHours} h${minutos > 0 ? ' e $minutos min' : ''}';
  return 'Fecha em $minutos min';
}

/// C02 Convite (público, sem login). Mostra só números (D-14.7). Recarrega a cada 30 s e ao voltar
/// ao foco. Lotado ou com aprovação pendente, mostra C04 no lugar.
class C02ConviteTela extends ConsumerStatefulWidget {
  const C02ConviteTela({super.key, required this.codigo});
  final String codigo;

  @override
  ConsumerState<C02ConviteTela> createState() => _C02ConviteTelaState();
}

class _C02ConviteTelaState extends ConsumerState<C02ConviteTela> {
  Timer? _timer;
  AppLifecycleListener? _ciclo;

  void _recarregar() => ref.invalidate(conviteProvider(widget.codigo));

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _recarregar());
    _ciclo = AppLifecycleListener(onResume: _recarregar);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ciclo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final convite = ref.watch(conviteProvider(widget.codigo));
    final r = convite.value;
    final Widget corpo;
    if (r != null) {
      corpo = switch (r.situacao) {
        SituacaoConvite.inexistente => _Mensagem(mensagemDoCodigo('convite_inexistente')),
        SituacaoConvite.revogado => _Mensagem(mensagemDoCodigo('convite_revogado')),
        SituacaoConvite.ok when !(r.bolao?.aberto ?? false) => _NaoAberto(bolao: r.bolao!),
        SituacaoConvite.ok when mostrarC04(r) => C04RestritoTela(codigo: widget.codigo, resumo: r),
        SituacaoConvite.ok => _Convite(codigo: widget.codigo, resumo: r),
      };
    } else if (convite.hasError) {
      final e = convite.error;
      corpo = _Mensagem(
        e is ErroApp && e.codigo == 'muitas_tentativas' ? e.mensagem : 'Sem internet para carregar este convite',
        acao: TextButton(onPressed: _recarregar, child: const Text('Tentar novamente')),
      );
    } else {
      corpo = const Center(child: CircularProgressIndicator());
    }
    final podeReservar = r != null && r.situacao == SituacaoConvite.ok && (r.bolao?.aberto ?? false) && !mostrarC04(r);
    // PGX-471: quem já está no bolão reserva "mais cotas" (até o máximo), não "participa" de novo.
    final jaTenho = r?.minhaSituacao?.cotas ?? 0;
    final maximo = r?.bolao?.maxPorPessoa ?? 0;
    final mostrarReservar = podeReservar && (jaTenho == 0 || maximo == 0 || jaTenho < maximo);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: CoresCotaCerta.nuvem,
        leading: IconButton(
          tooltip: 'Voltar',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/inicio'),
        ),
        title: const Text('Cota Certa', style: TextStyle(fontSize: 16)),
      ),
      body: CorpoLimitado(child: corpo),
      bottomNavigationBar: mostrarReservar
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: FilledButton(
                  key: const Key('c02-participar'),
                  onPressed: () => context.go('/b/${widget.codigo}/reservar'),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  child: Text(jaTenho > 0 ? 'Reservar mais cotas' : 'Quero participar'),
                ),
              ),
            )
          : null,
    );
  }
}

class _Mensagem extends StatelessWidget {
  const _Mensagem(this.texto, {this.acao});
  final String texto;
  final Widget? acao;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FaixaAviso(texto, tipo: TipoFaixa.alerta, acao: acao),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: () => context.go('/inicio'), child: const Text('Ir para o início')),
          ],
        ),
      );
}

/// Bolão fora de `aberto`: mostra o estado, sem botão de participar (L-23).
class _NaoAberto extends StatelessWidget {
  const _NaoAberto({required this.bolao});
  final BolaoConvite bolao;
  @override
  Widget build(BuildContext context) {
    final texto = switch (bolao.estado) {
      'cancelado' => 'Este bolão foi cancelado.',
      _ => bolao.fechaEm == null ? 'As reservas deste bolão estão fechadas.' : 'Reservas fechadas em ${formatarDataHora(bolao.fechaEm!)}.',
    };
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TituloTela(bolao.nome),
          const SizedBox(height: 12),
          FaixaAviso(texto, tipo: TipoFaixa.alerta),
        ],
      ),
    );
  }
}

class _Convite extends ConsumerWidget {
  const _Convite({required this.codigo, required this.resumo});
  final String codigo;
  final ResumoConvite resumo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = resumo.bolao!;
    final c = resumo.contagens ?? const ContagensConvite(livres: 0, reservadas: 0, pagas: 0, disponiveis: 0, participantes: 0);
    final agora = ref.watch(agoraProvider)();
    final minha = resumo.minhaSituacao;
    final ocupadas = c.reservadas + c.pagas;
    final org = b.organizador;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(color: CoresCotaCerta.tinta, borderRadius: BorderRadius.circular(999)),
              child: const Text('Convite', style: TextStyle(color: CoresCotaCerta.nuvem, fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 10),
          TituloTela(b.nome),
          if (b.concursoNome != null) ...[
            const SizedBox(height: 4),
            Text(
              '${b.concursoNome}${b.fechaEm == null ? '' : ' · reservas até ${formatarDataHora(b.fechaEm!)}'}',
              style: const TextStyle(color: CoresCotaCerta.textoSecundario),
            ),
          ],
          if (minha != null && minha.cotas > 0) ...[
            const SizedBox(height: 12),
            FaixaAviso(
              'Você já está neste bolão',
              acao: TextButton(onPressed: () => context.go('/bilhetes'), child: const Text('Ver minha reserva')),
            ),
          ],
          const SizedBox(height: 14),
          if (org != null)
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: CoresCotaCerta.esmeralda,
                  child: Text(org.iniciais, style: const TextStyle(color: CoresCotaCerta.papel, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Organizado por ${org.nomeCurto}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (org.verificado)
                        const Text('celular verificado', style: TextStyle(color: CoresCotaCerta.textoSecundario, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: CoresCotaCerta.tinta, borderRadius: BorderRadius.circular(24)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${formatarCentavos(b.cotaCt)} por cota',
                  style: const TextStyle(fontFamily: 'ClashDisplay', fontSize: 26, color: CoresCotaCerta.nuvem),
                ),
                const SizedBox(height: 4),
                Text(
                  '${c.disponiveis} cotas restantes de ${b.totalCotas} · até ${b.maxPorPessoa} por pessoa',
                  style: const TextStyle(color: Color(0xFFA9BDB5)),
                ),
                if (b.fechaEm != null) ...[
                  const SizedBox(height: 4),
                  Text(contagemRegressiva(agora, b.fechaEm!), style: const TextStyle(color: CoresCotaCerta.menta, fontWeight: FontWeight.w700)),
                ],
                const SizedBox(height: 12),
                Semantics(
                  label: '$ocupadas de ${b.totalCotas} cotas reservadas, ${c.pagas} pagas',
                  excludeSemantics: true,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      height: 12,
                      child: Stack(
                        children: [
                          Container(color: const Color(0xFF24413A)),
                          FractionallySizedBox(
                            widthFactor: b.totalCotas == 0 ? 0 : (ocupadas / b.totalCotas).clamp(0.0, 1.0),
                            child: Container(color: CoresCotaCerta.ouro),
                          ),
                          FractionallySizedBox(
                            widthFactor: b.totalCotas == 0 ? 0 : (c.pagas / b.totalCotas).clamp(0.0, 1.0),
                            child: Container(color: CoresCotaCerta.menta),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text('$ocupadas reservadas · ${c.pagas} pagas', style: const TextStyle(color: Color(0xFFA9BDB5), fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            c.participantes == 0 ? 'Seja o primeiro a reservar' : 'Já estão dentro: ${c.participantes} ${c.participantes == 1 ? 'pessoa' : 'pessoas'}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          Semantics(header: true, child: const Text('Como funciona', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18))),
          const SizedBox(height: 8),
          const _Passo(1, 'Reserve sua cota aqui.'),
          const _Passo(2, 'Pague por Pix direto ao organizador.'),
          const _Passo(3, 'Acompanhe quem pagou, os jogos e a foto dos bilhetes.'),
          if (resumo.combinados != null && resumo.combinados!.itens.isNotEmpty) ...[
            const SizedBox(height: 16),
            Semantics(header: true, child: const Text('Combinados', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18))),
            const SizedBox(height: 8),
            for (final item in resumo.combinados!.itens.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  '),
                    Expanded(child: Text(item)),
                  ],
                ),
              ),
            if (resumo.combinados!.itens.length > 3)
              Text(
                'e mais ${resumo.combinados!.itens.length - 3}; você lê todos antes de reservar.',
                style: const TextStyle(color: CoresCotaCerta.textoSecundario),
              ),
          ],
          const SizedBox(height: 20),
          const Text('O Cota Certa não recebe dinheiro nem registra apostas.', style: TextStyle(color: CoresCotaCerta.textoSecundario)),
          const SizedBox(height: 4),
          const Text('Só participe se conhecer quem organiza.', style: TextStyle(color: CoresCotaCerta.textoSecundario)),
        ],
      ),
    );
  }
}

class _Passo extends StatelessWidget {
  const _Passo(this.n, this.texto);
  final int n;
  final String texto;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            CircleAvatar(radius: 12, backgroundColor: CoresCotaCerta.menta, child: Text('$n', style: const TextStyle(fontSize: 12, color: CoresCotaCerta.tinta))),
            const SizedBox(width: 10),
            Expanded(child: Text(texto)),
          ],
        ),
      );
}
