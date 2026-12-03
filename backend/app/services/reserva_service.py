"""Reserva do cliente sem login: criação (tarefa 14 — HU01, CT01, CT02, CT04), pagamento
(tarefa 15 — CT01, CT13), expiração (tarefa 53 — CT03) e cancelamento (tarefa 16 — HU02, CT05,
CT06, CT14).

A reserva nasce ``aguardando_pagamento`` e já ocupa o horário (``reservado``), para que
ninguém mais o reserve enquanto o cliente paga. O prazo para pagar fica em ``expira_em``
(``RESERVA_PRAZO_PAGAMENTO_MINUTOS``). Com o pagamento aprovado, a reserva vira
``confirmada``; vencido o prazo, ``expirada``, e o horário volta a ficar livre (CT03). Quem
expira as reservas vencidas é a rotina ``expirar_reservas_vencidas`` (tarefa 53), executada
periodicamente pela API (``app.core.agendador``) ou pelo script ``app.scripts.expirar_reservas``.

Conclusão (tarefa 24): a reserva confirmada vira ``concluida`` quando o horário termina. Quem
faz isso é a mesma rotina periódica (``concluir_reservas_encerradas``); a consulta e a avaliação
também concluem na hora a reserva que ela ainda não alcançou. Só a reserva concluída pode ser
avaliada (CT19, CT20).

Consulta (tarefas 18 e 49): o cliente consulta a reserva pelo código; o dono lista as reservas
das suas quadras.
"""

import secrets
from datetime import date, datetime, timedelta
from decimal import Decimal
from zoneinfo import ZoneInfo

from pydantic import TypeAdapter
from sqlalchemy import and_, func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload

from app.core.config import settings
from app.core.exceptions import (
    AcessoNegadoError,
    ConflitoError,
    NaoEncontradoError,
    PagamentoRecusadoError,
    RegraNegocioError,
)
from app.core.tempo import agora_local
from app.db.base import utcnow
from app.models import (
    Cancelamento,
    Estorno,
    HorarioQuadra,
    Pagamento,
    PapelUsuario,
    Quadra,
    Reserva,
    StatusHorario,
    StatusPagamento,
    StatusReserva,
    Usuario,
)
from app.schemas.common import DataHora
from app.schemas.reserva import CancelamentoCriar, PagamentoCriar, ReservaCriar
from app.services import estorno_service, horario_service
from app.services.provedor_pagamento import obter_provedor
from app.services.quadra_service import escapar_like

# Reservas que ocupam o horário e contam no limite diário do cliente.
STATUS_ATIVOS = (
    StatusReserva.AGUARDANDO_PAGAMENTO,
    StatusReserva.CONFIRMADA,
    StatusReserva.CONCLUIDA,
)

# Sem letras e números fáceis de confundir (0/O, 1/I/L), para o cliente digitar o código.
_ALFABETO_CODIGO = "23456789ABCDEFGHJKMNPQRSTUVWXYZ"
_TAMANHO_CODIGO = 8


def _gerar_codigo(db: Session) -> str:
    """Código curto e único, ex.: ``MZ-7K4P2QXA``. A chance de repetição é desprezível, mas a
    existência é conferida antes de usar."""
    while True:
        codigo = "MZ-" + "".join(secrets.choice(_ALFABETO_CODIGO) for _ in range(_TAMANHO_CODIGO))
        if db.scalar(select(Reserva.id).where(Reserva.codigo == codigo)) is None:
            return codigo


def _obter_ou_criar_cliente(db: Session, dados: ReservaCriar) -> Usuario:
    """Identifica o cliente pelo e-mail (D1). Na primeira reserva, cria o cliente sem senha.

    Os dados de um cliente já existente não são alterados: qualquer pessoa pode digitar um
    e-mail, e a reserva não deve permitir trocar o nome ou o telefone de outra pessoa.
    """
    cliente = db.scalar(select(Usuario).where(Usuario.email == dados.email))
    if cliente is None:
        cliente = Usuario(
            nome=dados.nome,
            email=dados.email,
            telefone=dados.telefone,
            papel=PapelUsuario.CLIENTE,
            senha_hash=None,
        )
        db.add(cliente)
        db.flush()
    elif not cliente.ativo:
        raise AcessoNegadoError(
            "Este e-mail está desativado e não pode fazer reservas.", code="CLIENTE_INATIVO"
        )
    return cliente


def _validar_limite_diario(db: Session, cliente: Usuario, horario: HorarioQuadra) -> None:
    """No máximo ``LIMITE_RESERVAS_DIA_CLIENTE`` reservas ativas do cliente para a mesma data,
    somando todas as quadras."""
    reservas_no_dia = db.scalar(
        select(func.count())
        .select_from(Reserva)
        .join(HorarioQuadra, Reserva.horario_id == HorarioQuadra.id)
        .where(
            Reserva.cliente_id == cliente.id,
            Reserva.status.in_(STATUS_ATIVOS),
            HorarioQuadra.data == horario.data,
        )
    )
    limite = settings.limite_reservas_dia_cliente
    if reservas_no_dia >= limite:
        raise RegraNegocioError(
            f"Cada cliente pode ter no máximo {limite} reservas no mesmo dia.",
            code="LIMITE_RESERVAS_DIA",
            extra={"limite": limite},
        )


def criar_reserva(db: Session, dados: ReservaCriar) -> Reserva:
    """Cria a reserva aguardando pagamento e ocupa o horário.

    Ordem das validações: horário (existe, é da quadra, está livre e no futuro: CT02), limite
    de jogadores da quadra (CT04), cliente ativo e limite diário de reservas.
    """
    horario = horario_service.obter_horario_para_reserva(db, dados.quadra_id, dados.horario_id)
    quadra = horario.quadra

    if dados.quantidade_jogadores > quadra.limite_jogadores:
        raise RegraNegocioError(
            f"Esta quadra permite no máximo {quadra.limite_jogadores} jogadores.",
            code="LIMITE_JOGADORES_EXCEDIDO",
            extra={"limite_jogadores": quadra.limite_jogadores},
        )

    cliente = _obter_ou_criar_cliente(db, dados)
    _validar_limite_diario(db, cliente, horario)

    agora = utcnow()
    reserva = Reserva(
        codigo=_gerar_codigo(db),
        cliente=cliente,
        quadra=quadra,
        horario=horario,
        quantidade_jogadores=dados.quantidade_jogadores,
        valor_total=horario.preco_efetivo,  # horário de 1 hora: o preço do horário
        status=StatusReserva.AGUARDANDO_PAGAMENTO,
        expira_em=agora + timedelta(minutes=settings.reserva_prazo_pagamento_minutos),
        observacoes=dados.observacoes,
    )
    horario.status = StatusHorario.RESERVADO
    db.add(reserva)
    try:
        db.commit()
    except IntegrityError:  # ex.: o mesmo e-mail novo usado em duas reservas simultâneas
        db.rollback()
        raise ConflitoError(
            "Não foi possível concluir a reserva agora. Tente novamente.",
            code="RESERVA_CONFLITO",
        ) from None
    return reserva


# --- Pagamento (tarefa 15) ------------------------------------------------------------------

_MOTIVO_STATUS = {
    StatusReserva.CONFIRMADA: ("Esta reserva já está paga.", "RESERVA_JA_CONFIRMADA"),
    StatusReserva.EXPIRADA: (
        "O prazo para pagar esta reserva terminou. Faça uma nova reserva.",
        "RESERVA_EXPIRADA",
    ),
    StatusReserva.CANCELADA: ("Esta reserva foi cancelada.", "RESERVA_CANCELADA"),
    StatusReserva.CONCLUIDA: ("Esta reserva já foi concluída.", "RESERVA_CONCLUIDA"),
}


def obter_reserva_por_codigo(db: Session, codigo: str, *, travar: bool = False) -> Reserva:
    """Busca pelo código (sem diferenciar maiúsculas e espaços nas pontas). ``travar`` faz
    ``SELECT ... FOR UPDATE``, para que dois pagamentos da mesma reserva não corram juntos."""
    consulta = select(Reserva).where(Reserva.codigo == codigo.strip().upper())
    if travar:
        consulta = consulta.with_for_update()
    reserva = db.scalar(consulta)
    if reserva is None:
        raise NaoEncontradoError("Reserva não encontrada.", code="RESERVA_NAO_ENCONTRADA")
    return reserva


def prazo_de_pagamento_vencido(reserva: Reserva) -> bool:
    return (
        reserva.status == StatusReserva.AGUARDANDO_PAGAMENTO
        and reserva.expira_em is not None
        and reserva.expira_em <= utcnow()
    )


MOTIVO_EXPIRACAO = "Prazo para pagamento encerrado sem pagamento aprovado."


def dentro_do_prazo_de_cancelamento(horario: HorarioQuadra) -> bool:
    """Se faltam pelo menos ``CANCELAMENTO_ANTECEDENCIA_HORAS`` (24) para o início do horário.
    Data e hora do horário são locais (``app.core.tempo``)."""
    inicio = datetime.combine(horario.data, horario.hora_inicio)
    return inicio - agora_local() >= timedelta(hours=settings.cancelamento_antecedencia_horas)


def _liberar_horario(horario: HorarioQuadra) -> None:
    """Devolve o horário à disponibilidade, a menos que o dono o tenha bloqueado."""
    if horario.status == StatusHorario.RESERVADO:
        horario.status = StatusHorario.DISPONIVEL


def expirar_reserva(reserva: Reserva) -> None:
    """Marca a reserva como expirada, libera o horário (CT03) e registra o cancelamento
    automático, com ``cancelado_por_id`` nulo (decisão D2). Não faz commit."""
    reserva.status = StatusReserva.EXPIRADA
    _liberar_horario(reserva.horario)
    if reserva.cancelamento is None:
        reserva.cancelamento = Cancelamento(
            cancelado_por_id=None,  # sistema
            motivo=MOTIVO_EXPIRACAO,
            dentro_regra_24h=dentro_do_prazo_de_cancelamento(reserva.horario),
            percentual_estorno=Decimal(0),  # nada foi pago
        )


def expirar_reservas_vencidas(db: Session, *, limite: int = 500) -> int:
    """Expira as reservas aguardando pagamento cujo prazo terminou e devolve quantas foram
    expiradas (tarefa 53, CT03).

    As reservas são travadas com ``FOR UPDATE SKIP LOCKED``: uma reserva sendo paga neste
    instante fica para a próxima execução (o pagamento a trava antes), e duas execuções
    simultâneas (ex.: vários workers da API) não processam a mesma reserva.
    """
    reservas = db.scalars(
        select(Reserva)
        .where(
            Reserva.status == StatusReserva.AGUARDANDO_PAGAMENTO,
            Reserva.expira_em <= utcnow(),
        )
        .order_by(Reserva.expira_em)
        .limit(limite)
        .with_for_update(skip_locked=True)
    ).all()
    for reserva in reservas:
        expirar_reserva(reserva)
    db.commit()
    return len(reservas)


def pagar_reserva(db: Session, codigo: str, dados: PagamentoCriar) -> tuple[Pagamento, Reserva]:
    """Cobra o valor da reserva pelo provedor de pagamento.

    - Aprovado: grava o pagamento ``pago`` e confirma a reserva (CT01).
    - Recusado: grava o pagamento ``falhou``, mantém a reserva aguardando pagamento e responde
      ``402 PAGAMENTO_RECUSADO`` (CT13). O cliente pode tentar de novo até ``expira_em``.
    - Prazo vencido: expira a reserva na hora, libera o horário e responde
      ``409 RESERVA_EXPIRADA``, mesmo que a rotina de expiração (tarefa 53) ainda não tenha
      passado por ela.
    - Cliente desativado pelo administrador: ``403 CLIENTE_INATIVO``, antes de qualquer outra
      verificação (a reserva pendente dele já foi cancelada na desativação).
    """
    reserva = obter_reserva_por_codigo(db, codigo, travar=True)
    if not reserva.cliente.ativo:
        raise AcessoNegadoError(
            "Este e-mail está desativado e não pode pagar reservas.", code="CLIENTE_INATIVO"
        )

    if prazo_de_pagamento_vencido(reserva):
        expirar_reserva(reserva)
        db.commit()
    if reserva.status != StatusReserva.AGUARDANDO_PAGAMENTO:
        detail, code = _MOTIVO_STATUS[reserva.status]
        raise ConflitoError(detail, code=code)

    resultado = obter_provedor().cobrar(
        referencia=reserva.codigo,
        valor=reserva.valor_total,
        metodo=dados.metodo,
        resultado_simulado=dados.resultado_simulado,
    )
    agora = utcnow()
    pagamento = Pagamento(
        reserva=reserva,
        metodo=dados.metodo,
        valor=reserva.valor_total,
        status=StatusPagamento.PAGO if resultado.aprovado else StatusPagamento.FALHOU,
        codigo_transacao=resultado.codigo_transacao,
        pago_em=agora if resultado.aprovado else None,
    )
    db.add(pagamento)
    if resultado.aprovado:
        reserva.status = StatusReserva.CONFIRMADA
        reserva.confirmada_em = agora
    db.commit()

    if not resultado.aprovado:
        raise PagamentoRecusadoError(
            "O pagamento não foi aprovado e a reserva não foi confirmada. "
            "Tente novamente ou use outro método antes do fim do prazo.",
            extra={
                "motivo": resultado.motivo,
                "expira_em": TypeAdapter(DataHora).dump_python(reserva.expira_em, mode="json"),
            },
        )
    return pagamento, reserva


# --- Conclusão (tarefa 24) -------------------------------------------------------------------


def fim_do_horario(horario: HorarioQuadra) -> datetime:
    """Data e hora locais em que o horário termina."""
    fim = datetime.combine(horario.data, horario.hora_fim)
    if horario.hora_fim <= horario.hora_inicio:  # termina à meia-noite (ou depois dela)
        fim += timedelta(days=1)
    return fim


def horario_encerrado(reserva: Reserva) -> bool:
    """Se a reserva está confirmada e o horário dela já terminou."""
    return (
        reserva.status == StatusReserva.CONFIRMADA
        and fim_do_horario(reserva.horario) <= agora_local()
    )


def concluir_reserva(reserva: Reserva) -> None:
    """Marca a reserva confirmada como concluída: o cliente usou a quadra. Não faz commit."""
    reserva.status = StatusReserva.CONCLUIDA
    reserva.concluida_em = utcnow()


def concluir_reservas_encerradas(db: Session, *, limite: int = 500) -> list[Reserva]:
    """Conclui as reservas confirmadas cujo horário já terminou e devolve as concluídas (para o
    pedido de avaliação por e-mail). Como na expiração, ``SKIP LOCKED`` deixa de lado as
    reservas em uso por outra requisição, que ficam para a próxima execução."""
    agora = agora_local()
    reservas = db.scalars(
        select(Reserva)
        .join(Reserva.horario)
        .where(
            Reserva.status == StatusReserva.CONFIRMADA,
            or_(
                HorarioQuadra.data < agora.date(),
                and_(HorarioQuadra.data == agora.date(), HorarioQuadra.hora_fim <= agora.time()),
            ),
        )
        .order_by(HorarioQuadra.data, HorarioQuadra.hora_fim)
        .limit(limite)
        .with_for_update(skip_locked=True, of=Reserva)
    ).all()
    # Confere de novo em Python: um horário que termina à meia-noite passa no filtro acima.
    concluidas = [r for r in reservas if fim_do_horario(r.horario) <= agora]
    for reserva in concluidas:
        concluir_reserva(reserva)
    db.commit()
    return concluidas


def atualizar_situacao(reserva: Reserva) -> bool:
    """Põe a reserva na situação real, sem esperar a rotina periódica: expira a que passou do
    prazo de pagamento e conclui a confirmada cujo horário terminou. Devolve se a reserva foi
    concluída agora. Não faz commit."""
    if prazo_de_pagamento_vencido(reserva):
        expirar_reserva(reserva)
    elif horario_encerrado(reserva):
        concluir_reserva(reserva)
        return True
    return False


def deve_pedir_avaliacao(reserva: Reserva) -> bool:
    """O pedido de avaliação vai para o cliente da reserva recém-concluída, se ele estiver
    ativo (um cliente desativado não pode avaliar) e ainda não tiver avaliado."""
    return (
        reserva.status == StatusReserva.CONCLUIDA
        and reserva.cliente.ativo
        and reserva.avaliacao is None
    )


# --- Cancelamento pelo cliente (tarefa 16) ---------------------------------------------------


def valor_pago(reserva: Reserva) -> Decimal:
    return sum(
        (p.valor for p in reserva.pagamentos if p.status == StatusPagamento.PAGO), Decimal(0)
    )


def valor_do_estorno(reserva: Reserva) -> Decimal:
    """Quanto do valor pago volta ao cliente, conforme o ``percentual_estorno`` do
    cancelamento: a soma dos estornos solicitados (tarefa 54)."""
    cancelamento = reserva.cancelamento
    if cancelamento is None:
        return Decimal(0)
    return sum((e.valor for e in cancelamento.estornos), Decimal(0))


def cancelar_reserva(db: Session, codigo: str, dados: CancelamentoCriar) -> Reserva:
    """Cancela a reserva a pedido do cliente (HU02).

    - O código da reserva basta para identificá-la (é aleatório e só chega ao cliente).
    - Confirmada: só com pelo menos 24 horas de antecedência (CT05). Com menos, a resposta é
      ``422 PRAZO_CANCELAMENTO_EXCEDIDO`` e nada muda (CT06). Dentro do prazo, o
      ``percentual_estorno`` é ``ESTORNO_PERCENTUAL_DENTRO_PRAZO`` (100%).
    - Aguardando pagamento: pode ser cancelada a qualquer momento, sem estorno (nada foi
      pago). O prazo vencido expira a reserva e responde ``409 RESERVA_EXPIRADA``.
    - O horário volta para a disponibilidade e o cancelamento é registrado com o cliente em
      ``cancelado_por_id`` (D2). O aviso ao dono (CT14) é enviado pela rota, depois do commit.
    """
    reserva = obter_reserva_por_codigo(db, codigo, travar=True)

    if prazo_de_pagamento_vencido(reserva):
        expirar_reserva(reserva)
        db.commit()
    if reserva.status not in (StatusReserva.AGUARDANDO_PAGAMENTO, StatusReserva.CONFIRMADA):
        detail, code = _MOTIVO_STATUS[reserva.status]
        raise ConflitoError(detail, code=code)

    dentro_do_prazo = dentro_do_prazo_de_cancelamento(reserva.horario)
    if reserva.status == StatusReserva.CONFIRMADA and not dentro_do_prazo:
        horas = settings.cancelamento_antecedencia_horas
        raise RegraNegocioError(
            f"O prazo para cancelar terminou: o cancelamento só é permitido até {horas} horas "
            "antes do início do horário.",
            code="PRAZO_CANCELAMENTO_EXCEDIDO",
            extra={"antecedencia_minima_horas": horas},
        )

    houve_pagamento = valor_pago(reserva) > 0
    reserva.status = StatusReserva.CANCELADA
    _liberar_horario(reserva.horario)
    cancelamento = Cancelamento(
        cancelado_por_id=reserva.cliente_id,
        motivo=dados.motivo,
        dentro_regra_24h=dentro_do_prazo,
        percentual_estorno=(
            Decimal(settings.estorno_percentual_dentro_prazo) if houve_pagamento else Decimal(0)
        ),
    )
    reserva.cancelamento = cancelamento
    estornos = estorno_service.solicitar_estornos(cancelamento, reserva.pagamentos)
    db.add_all(estornos)
    db.commit()  # o cancelamento vale mesmo que o provedor falhe: o estorno fica pendente

    for estorno in estornos:  # tarefa 54: devolve o valor pelo provedor de pagamento
        estorno_service.processar_estorno(db, estorno.id)
    db.refresh(cancelamento)
    return reserva


# --- Cancelamento pela administração, ao desativar uma conta (tarefa 21) ---------------------

_CANCELAVEIS = (StatusReserva.AGUARDANDO_PAGAMENTO, StatusReserva.CONFIRMADA)

MOTIVO_CLIENTE_DESATIVADO = (
    "Reserva cancelada pela administração: a conta do cliente foi desativada antes do pagamento."
)
MOTIVO_DONO_DESATIVADO = (
    "Reserva cancelada pela administração: a conta do proprietário da quadra foi desativada. "
    "Todo valor pago é devolvido ao cliente."
)


def _cancelar_pela_administracao(
    reserva: Reserva, admin: Usuario, motivo: str, percentual: Decimal
) -> list[Estorno]:
    """Cancela a reserva em nome do administrador, sem a regra das 24 horas, e devolve os
    estornos a processar. Prazo de pagamento vencido vira expiração. Não faz commit."""
    if prazo_de_pagamento_vencido(reserva):
        expirar_reserva(reserva)
        return []
    reserva.status = StatusReserva.CANCELADA
    _liberar_horario(reserva.horario)
    cancelamento = Cancelamento(
        cancelado_por_id=admin.id,
        motivo=motivo,
        dentro_regra_24h=dentro_do_prazo_de_cancelamento(reserva.horario),
        percentual_estorno=percentual if valor_pago(reserva) > 0 else Decimal(0),
    )
    reserva.cancelamento = cancelamento
    return estorno_service.solicitar_estornos(cancelamento, reserva.pagamentos)


def _com_dados_da_reserva(consulta):
    return consulta.options(
        selectinload(Reserva.quadra).selectinload(Quadra.dono),
        selectinload(Reserva.horario),
        selectinload(Reserva.cliente),
        selectinload(Reserva.pagamentos),
    ).with_for_update(of=Reserva)


def cancelar_reservas_do_usuario_desativado(
    db: Session, usuario: Usuario, admin: Usuario
) -> tuple[list[Reserva], list[Estorno]]:
    """Cancela as reservas afetadas pela desativação da conta. Não faz commit.

    - Como cliente: as reservas ainda **não pagas** são canceladas e os horários, liberados.
      As já pagas continuam (o cliente ainda pode cancelá-las pelo código).
    - Como dono: todas as reservas aguardando pagamento ou confirmadas das quadras dele cujo
      horário ainda não começou são canceladas, com estorno de **100%** do valor pago,
      independentemente da regra das 24 horas.

    O motivo fica em ``cancelamentos.motivo`` e o administrador, em ``cancelado_por_id``.
    Devolve as reservas canceladas (para os e-mails) e os estornos a enviar ao provedor
    depois do commit.
    """
    canceladas: list[Reserva] = []
    estornos: list[Estorno] = []

    pendentes = db.scalars(
        _com_dados_da_reserva(
            select(Reserva).where(
                Reserva.cliente_id == usuario.id,
                Reserva.status == StatusReserva.AGUARDANDO_PAGAMENTO,
            )
        )
    ).all()
    for reserva in pendentes:
        estornos += _cancelar_pela_administracao(
            reserva, admin, MOTIVO_CLIENTE_DESATIVADO, Decimal(0)
        )
        canceladas.append(reserva)

    if usuario.papel == PapelUsuario.DONO_QUADRA:
        agora = agora_local()
        hoje, hora = agora.date(), agora.time()
        das_quadras = db.scalars(
            _com_dados_da_reserva(
                select(Reserva)
                .join(Reserva.quadra)
                .join(Reserva.horario)
                .where(
                    Quadra.dono_id == usuario.id,
                    Reserva.status.in_(_CANCELAVEIS),
                    or_(
                        HorarioQuadra.data > hoje,
                        and_(HorarioQuadra.data == hoje, HorarioQuadra.hora_inicio > hora),
                    ),
                )
                .order_by(HorarioQuadra.data, HorarioQuadra.hora_inicio, Reserva.id)
            )
        ).all()
        for reserva in das_quadras:
            if reserva.status not in _CANCELAVEIS:  # já cancelada acima, como cliente
                continue
            estornos += _cancelar_pela_administracao(
                reserva, admin, MOTIVO_DONO_DESATIVADO, Decimal(100)
            )
            canceladas.append(reserva)

    db.add_all(estornos)
    return [r for r in canceladas if r.status == StatusReserva.CANCELADA], estornos


# --- Consulta (tarefas 18 e 49) --------------------------------------------------------------


def consultar_reserva(db: Session, codigo: str) -> tuple[Reserva, bool]:
    """A reserva pelo código recebido por e-mail, com pagamentos e cancelamento, e se ela foi
    concluída nesta consulta (para a rota enviar o pedido de avaliação).

    Se o prazo de pagamento já venceu, ou o horário da reserva confirmada já terminou, e a rotina
    periódica ainda não passou, a reserva é expirada ou concluída aqui, para o cliente ver a
    situação real.
    """
    reserva = obter_reserva_por_codigo(db, codigo, travar=True)
    concluida_agora = atualizar_situacao(reserva)
    db.commit()
    return reserva, concluida_agora


def limite_para_cancelar(reserva: Reserva) -> datetime | None:
    """Até quando a reserva confirmada pode ser cancelada com estorno (data e hora locais, com o
    fuso). ``None`` para os outros status."""
    if reserva.status != StatusReserva.CONFIRMADA:
        return None
    horario = reserva.horario
    inicio = datetime.combine(horario.data, horario.hora_inicio)
    limite = inicio - timedelta(hours=settings.cancelamento_antecedencia_horas)
    return limite.replace(tzinfo=ZoneInfo(settings.fuso_horario))


def cancelamento_permitido(reserva: Reserva) -> bool:
    """Mesma regra de ``cancelar_reserva``: aguardando pagamento, a qualquer momento;
    confirmada, só com a antecedência mínima (CT05/CT06)."""
    if reserva.status == StatusReserva.AGUARDANDO_PAGAMENTO:
        return not prazo_de_pagamento_vencido(reserva)
    if reserva.status == StatusReserva.CONFIRMADA:
        return dentro_do_prazo_de_cancelamento(reserva.horario)
    return False


def _listar_reservas_filtradas(
    db: Session,
    *,
    pagina: int,
    por_pagina: int,
    dono_id: int | None = None,
    nome_quadra: str | None = None,
    status: list[StatusReserva] | None = None,
    data_inicio: date | None = None,
    data_fim: date | None = None,
) -> tuple[list[Reserva], int]:
    """Reservas das quadras do dono, ordenadas pela data e hora do horário. ``nome_quadra`` casa
    por palavras (todas precisam aparecer no nome da quadra, sem diferenciar maiúsculas).
    ``data_inicio`` e ``data_fim`` filtram pela data do horário (inclusive)."""
    if data_inicio and data_fim and data_inicio > data_fim:
        raise RegraNegocioError(
            "A data inicial deve ser anterior ou igual à data final.", code="PERIODO_INVALIDO"
        )
    filtros = []

    if dono_id is not None:
        filtros.append(Quadra.dono_id == dono_id)
    for palavra in (nome_quadra or "").split():
        filtros.append(Quadra.nome.ilike(f"%{escapar_like(palavra)}%", escape="\\"))
    if status:
        filtros.append(Reserva.status.in_(status))
    if data_inicio:
        filtros.append(HorarioQuadra.data >= data_inicio)
    if data_fim:
        filtros.append(HorarioQuadra.data <= data_fim)

    base = select(Reserva).join(Reserva.quadra).join(Reserva.horario).where(*filtros)
    total = db.scalar(select(func.count()).select_from(base.subquery())) or 0
    reservas = db.scalars(
        base.options(
            selectinload(Reserva.quadra),
            selectinload(Reserva.horario),
            selectinload(Reserva.cliente),
        )
        .order_by(HorarioQuadra.data, HorarioQuadra.hora_inicio, Reserva.id)
        .limit(por_pagina)
        .offset((pagina - 1) * por_pagina)
    ).all()
    return list(reservas), total

def listar_reservas_do_dono(
    db: Session,
    dono: Usuario,
    *,
    pagina: int,
    por_pagina: int,
    nome_quadra: str | None = None,
    status: list[StatusReserva] | None = None,
    data_inicio: date | None = None,
    data_fim: date | None = None,
) -> tuple[list[Reserva], int]:
    """Lista exclusivamente as reservas das quadras do proprietário."""

    return _listar_reservas_filtradas(
        db,
        dono_id=dono.id,
        pagina=pagina,
        por_pagina=por_pagina,
        nome_quadra=nome_quadra,
        status=status,
        data_inicio=data_inicio,
        data_fim=data_fim,
    )

def listar_reservas_admin(
    db: Session,
    *,
    pagina: int,
    por_pagina: int,
    nome_quadra: str | None = None,
    status: list[StatusReserva] | None = None,
    data_inicio: date | None = None,
    data_fim: date | None = None,
) -> tuple[list[Reserva], int]:
    """Lista as reservas de todas as quadras para uso administrativo."""

    return _listar_reservas_filtradas(
        db,
        pagina=pagina,
        por_pagina=por_pagina,
        nome_quadra=nome_quadra,
        status=status,
        data_inicio=data_inicio,
        data_fim=data_fim,
    )
