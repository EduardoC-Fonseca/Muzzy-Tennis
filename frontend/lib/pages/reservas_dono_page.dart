import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/models/reserva.dart';
import 'package:muzzi_tennis/services/auth_session.dart';
import 'package:muzzi_tennis/services/dados_exemplo_quadras.dart';
import 'package:muzzi_tennis/services/reservas_dono_service.dart';
import 'package:muzzi_tennis/widgets/app_navbar.dart';
import 'package:muzzi_tennis/widgets/reserva_detalhes_dialog.dart';

const _diasSemana = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

enum _Periodo {
  proximas('Próximas'),
  passadas('Já passaram'),
  todas('Todas');

  const _Periodo(this.rotulo);
  final String rotulo;
}

/// Reservas de todas as quadras do dono, com os dados de contato dos clientes
/// (tarefas 34 e 61; HU04, CT11; contrato 6.17 e 7.15). Rota `/reservas-do-dono`.
class ReservasDonoPage extends StatelessWidget {
  const ReservasDonoPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthSession.instance,
      builder: (context, _) {
        final liberado = AuthSession.instance.ehDonoQuadra || usarDadosExemplo;
        return Scaffold(
          backgroundColor: AppTheme.fundoPreto,
          body: Column(
            children: [
              const AppNavebar(),
              Expanded(
                child: liberado
                    ? const _ListaReservasDono()
                    : Center(
                        child: Text(
                          'Esta área é exclusiva para proprietários de quadras.',
                          style: GoogleFonts.barlow(fontSize: 16, color: AppTheme.textoCinza),
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ListaReservasDono extends StatefulWidget {
  const _ListaReservasDono();

  @override
  State<_ListaReservasDono> createState() => _ListaReservasDonoState();
}

class _ListaReservasDonoState extends State<_ListaReservasDono> {
  static const _porPagina = 20;

  final _servico = ReservasDonoService();
  final _nomeController = TextEditingController();

  StatusReserva? _status;
  _Periodo _periodo = _Periodo.proximas;
  int _pagina = 1;

  bool _carregando = true;
  String? _erro;
  PaginaReservas? _resultado;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _buscar());
  }

  @override
  void dispose() {
    _nomeController.dispose();
    super.dispose();
  }

  FiltroReservasDono get _filtro {
    final agora = DateTime.now();
    final hoje = DateTime(agora.year, agora.month, agora.day);
    return FiltroReservasDono(
      nomeQuadra: _nomeController.text,
      status: _status,
      dataInicio: _periodo == _Periodo.proximas ? hoje : null,
      dataFim: _periodo == _Periodo.passadas ? hoje.subtract(const Duration(days: 1)) : null,
    );
  }

  Future<void> _buscar({int pagina = 1}) async {
    setState(() {
      _carregando = true;
      _erro = null;
      _pagina = pagina;
    });
    try {
      final resultado = await _servico.listar(_filtro, pagina: pagina, porPagina: _porPagina);
      if (!mounted) return;
      setState(() => _resultado = resultado);
    } catch (erro) {
      if (!mounted) return;
      setState(() => _erro = erro.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final larguraTela = MediaQuery.sizeOf(context).width;
    final margemHorizontal = larguraTela < 600 ? 16.0 : larguraTela < 900 ? 24.0 : 48.0;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        margemHorizontal,
        24,
        margemHorizontal,
        40,
      ),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'ÁREA DO PROPRIETÁRIO',
              style: GoogleFonts.barlowCondensed(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
                color: AppTheme.verdeMuzziTennis,
              ),
            ),
            Text(
              'RESERVAS DAS MINHAS QUADRAS',
              style: GoogleFonts.barlowCondensed(
                fontSize: larguraTela < 600 ? 32 : 44,
                fontWeight: FontWeight.w900,
                color: AppTheme.textoBranco,
              ),
            ),
            Text(
              'Veja quem reservou, quando e como falar com o cliente.',
              style: GoogleFonts.barlow(
                fontSize: 16,
                color: AppTheme.textoCinza,
              ),
            ),
            const SizedBox(height: 20),
            _filtros(),
            const SizedBox(height: 20),
            _conteudo(),
          ],
        ),
      ),
    );
  }

  Widget _filtros() {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 280,
          child: TextField(
            controller: _nomeController,
            onSubmitted: (_) => _buscar(),
            decoration: const InputDecoration(
              labelText: 'Nome da quadra',
              prefixIcon: Icon(Icons.search),
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
        ),
        SizedBox(
          width: 230,
          child: DropdownButtonFormField<StatusReserva?>(
            initialValue: _status,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Situação',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem<StatusReserva?>(value: null, child: Text('Todas')),
              for (final status in StatusReserva.values)
                DropdownMenuItem<StatusReserva?>(value: status, child: Text(status.rotulo)),
            ],
            onChanged: (valor) {
              setState(() => _status = valor);
              _buscar();
            },
          ),
        ),
        SegmentedButton<_Periodo>(
          segments: [
            for (final periodo in _Periodo.values)
              ButtonSegment(value: periodo, label: Text(periodo.rotulo)),
          ],
          selected: {_periodo},
          showSelectedIcon: false,
          onSelectionChanged: (selecao) {
            setState(() => _periodo = selecao.first);
            _buscar();
          },
        ),
        IconButton(
          tooltip: 'Atualizar',
          onPressed: _carregando ? null : () => _buscar(pagina: _pagina),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    );
  }

  Widget _conteudo() {
    if (_carregando && _resultado == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 60),
        child: Center(child: CircularProgressIndicator(color: AppTheme.verdeMuzziTennis)),
      );
    }
    if (_erro != null) {
      return _mensagem(Icons.error_outline, _erro!);
    }
    final resultado = _resultado!;
    if (resultado.itens.isEmpty) {
      return _mensagem(
        Icons.event_available_outlined,
        _periodo == _Periodo.proximas
            ? 'Nenhuma reserva futura com estes filtros.'
            : 'Nenhuma reserva encontrada com estes filtros.',
      );
    }
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: _carregando ? 0.4 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            resultado.total == 1 ? '1 reserva' : '${resultado.total} reservas',
            style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza),
          ),
          const SizedBox(height: 12),
          for (final reserva in resultado.itens) ...[
            _CartaoReserva(
              reserva: reserva,
              onTap: () => ReservaDetalhesDialog.mostrar(
                context,
                reserva,
                exibirContatoCliente: true,
                telefoneCliente: reserva.clienteTelefone,
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (resultado.totalPaginas > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Página anterior',
                  onPressed: _carregando || _pagina <= 1 ? null : () => _buscar(pagina: _pagina - 1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  'Página $_pagina de ${resultado.totalPaginas}',
                  style: GoogleFonts.barlow(color: AppTheme.textoBranco),
                ),
                IconButton(
                  tooltip: 'Próxima página',
                  onPressed: _carregando || _pagina >= resultado.totalPaginas
                      ? null
                      : () => _buscar(pagina: _pagina + 1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _mensagem(IconData icone, String texto) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppTheme.superficiePreta,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.bordaPreta),
      ),
      child: Column(
        children: [
          Icon(icone, size: 40, color: AppTheme.textoCinza),
          const SizedBox(height: 10),
          Text(texto, textAlign: TextAlign.center, style: GoogleFonts.barlow(fontSize: 15, color: AppTheme.textoCinza)),
        ],
      ),
    );
  }
}

class _CartaoReserva extends StatelessWidget {
  final Reserva reserva;
  final VoidCallback onTap;

  const _CartaoReserva({required this.reserva, required this.onTap});

  Color get _corStatus => switch (reserva.status) {
        StatusReserva.confirmada => AppTheme.verdeMuzziTennis,
        StatusReserva.aguardandoPagamento => AppTheme.amareloAviso,
        StatusReserva.cancelada || StatusReserva.expirada => AppTheme.vermelhoErro,
        StatusReserva.concluida => AppTheme.textoCinza,
      };

  @override
  Widget build(BuildContext context) {
    final dia = reserva.data;
    final telefone = reserva.clienteTelefone;

    final estiloInfo = GoogleFonts.barlow(
      fontSize: 14,
      color: AppTheme.textoCinza,
    );

    final blocoData = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${_diasSemana[dia.weekday - 1]}, ${formatarData(dia).substring(0, 5)}',
          style: GoogleFonts.barlowCondensed(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppTheme.textoBranco,
          ),
        ),
        Text(
          '${reserva.horaInicio} – ${reserva.horaFim}',
          style: estiloInfo,
        ),
      ],
    );

    final blocoQuadra = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          reserva.quadraNome,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.barlow(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AppTheme.textoBranco,
          ),
        ),
        Text(
          '${reserva.codigo} · ${reserva.quantidadeJogadores} jogador(es)',
          style: estiloInfo,
        ),
      ],
    );

    final blocoCliente = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Icon(
              Icons.person_outline,
              size: 16,
              color: AppTheme.verdeMuzziTennis,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                reserva.clienteNome,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.barlow(
                  fontSize: 15,
                  color: AppTheme.textoBranco,
                ),
              ),
            ),
          ],
        ),
        SelectableText(
          reserva.clienteEmail,
          style: estiloInfo,
        ),
        if (telefone != null && telefone.trim().isNotEmpty)
          SelectableText(
            telefone,
            style: estiloInfo,
          ),
      ],
    );

    final blocoStatus = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 4,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _corStatus),
          ),
          child: Text(
            reserva.status.rotulo.toUpperCase(),
            style: GoogleFonts.barlowCondensed(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _corStatus,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          formatarReais(reserva.valorTotal),
          style: estiloInfo,
        ),
      ],
    );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.superficiePreta,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.bordaPreta),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final largura = constraints.maxWidth;

            // Desktop: quatro grupos distribuídos horizontalmente.
            if (largura >= 900) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: 2,
                    child: blocoData,
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    flex: 3,
                    child: blocoQuadra,
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    flex: 4,
                    child: blocoCliente,
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    flex: 2,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: blocoStatus,
                    ),
                  ),
                ],
              );
            }

            // Tablet: duas informações por linha.
            if (largura >= 580) {
              return Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: blocoData),
                      const SizedBox(width: 16),
                      Expanded(child: blocoQuadra),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: blocoCliente),
                      const SizedBox(width: 16),
                      Expanded(child: blocoStatus),
                    ],
                  ),
                ],
              );
            }

            // Celular: informações empilhadas.
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                blocoData,
                const SizedBox(height: 12),
                blocoQuadra,
                const SizedBox(height: 12),
                blocoCliente,
                const SizedBox(height: 12),
                blocoStatus,
              ],
            );
          },
        ),
      ),
    );
  }
}
