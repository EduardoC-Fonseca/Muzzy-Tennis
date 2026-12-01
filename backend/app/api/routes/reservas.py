"""Reservas do cliente, sem login: criação (tarefa 14), pagamento (tarefa 15) e cancelamento
(tarefa 16), com e-mails ao cliente (tarefa 69), e consulta pelo código (tarefas 18 e 49)."""

from fastapi import APIRouter, BackgroundTasks, status

from app.api.deps import DbSession
from app.schemas.reserva import (
    CancelamentoCriar,
    CancelamentoPublico,
    CancelamentoRealizado,
    EstornoPublico,
    PagamentoCriar,
    PagamentoPublico,
    PagamentoRealizado,
    ReservaCriar,
    ReservaDetalhada,
    ReservaPublica,
)
from app.services import notificacao, reserva_service

router = APIRouter(prefix="/reservas", tags=["Reservas"])


def _cancelamento_publico(reserva) -> CancelamentoPublico | None:
    cancelamento = reserva.cancelamento
    if cancelamento is None:
        return None
    return CancelamentoPublico(
        motivo=cancelamento.motivo,
        dentro_regra_24h=cancelamento.dentro_regra_24h,
        percentual_estorno=cancelamento.percentual_estorno,
        valor_estorno=reserva_service.valor_do_estorno(reserva),
        cancelado_em=cancelamento.cancelado_em,
        estornos=[EstornoPublico.model_validate(e) for e in cancelamento.estornos],
    )


@router.post(
    "",
    response_model=ReservaPublica,
    status_code=status.HTTP_201_CREATED,
    summary="Reservar um horário (cliente, sem login)",
)
def criar_reserva(dados: ReservaCriar, db: DbSession, tarefas: BackgroundTasks) -> ReservaPublica:
    """O cliente escolhe um horário disponível (``GET /quadras/{id}/horarios``) e se identifica
    pelo nome e e-mail. A reserva nasce ``aguardando_pagamento``, ocupa o horário e precisa ser
    paga até ``expira_em``. O cliente recebe por e-mail o código da reserva, o prazo para pagar
    e o link da tela de cancelamento (tarefa 69).

    Erros: ``404 HORARIO_NAO_ENCONTRADO``, ``409 HORARIO_INDISPONIVEL`` (CT02),
    ``409 HORARIO_PASSADO``, ``422 LIMITE_JOGADORES_EXCEDIDO`` (CT04),
    ``422 LIMITE_RESERVAS_DIA``, ``403 CLIENTE_INATIVO`` e ``422 VALIDACAO``.
    """
    reserva = reserva_service.criar_reserva(db, dados)
    tarefas.add_task(
        notificacao.enviar_email, notificacao.confirmacao_da_reserva_ao_cliente(reserva)
    )
    return ReservaPublica.model_validate(reserva)


@router.post(
    "/{codigo}/pagamento",
    response_model=PagamentoRealizado,
    status_code=status.HTTP_201_CREATED,
    summary="Pagar a reserva (pagamento simulado, sem login)",
    responses={402: {"description": "Pagamento recusado (CT13): a reserva não é confirmada"}},
)
def pagar_reserva(
    codigo: str, dados: PagamentoCriar, db: DbSession, tarefas: BackgroundTasks
) -> PagamentoRealizado:
    """Paga o ``valor_total`` da reserva pelo ``codigo`` recebido na criação. Aprovado, a reserva
    vira ``confirmada`` (CT01) e o cliente recebe a confirmação por e-mail, com a regra e o link
    de cancelamento (tarefa 69).

    Erros: ``402 PAGAMENTO_RECUSADO`` (CT13; dá para tentar de novo até ``expira_em``),
    ``404 RESERVA_NAO_ENCONTRADA``, ``409 RESERVA_EXPIRADA`` (prazo vencido: o horário é
    liberado), ``409 RESERVA_JA_CONFIRMADA``, ``409 RESERVA_CANCELADA``,
    ``409 RESERVA_CONCLUIDA`` e ``422 VALIDACAO``.
    """
    pagamento, reserva = reserva_service.pagar_reserva(db, codigo, dados)
    tarefas.add_task(
        notificacao.enviar_email, notificacao.confirmacao_do_pagamento_ao_cliente(reserva)
    )
    return PagamentoRealizado(
        pagamento=PagamentoPublico.model_validate(pagamento),
        reserva=ReservaPublica.model_validate(reserva),
    )


@router.post(
    "/{codigo}/cancelamento",
    response_model=CancelamentoRealizado,
    status_code=status.HTTP_201_CREATED,
    summary="Cancelar a reserva (cliente, sem login)",
)
def cancelar_reserva(
    codigo: str,
    db: DbSession,
    tarefas: BackgroundTasks,
    dados: CancelamentoCriar | None = None,
) -> CancelamentoRealizado:
    """O cliente cancela só com o ``codigo`` da reserva, sem login (HU02). O corpo é opcional e
    pode trazer o ``motivo``.
    O horário volta para a disponibilidade e o dono da quadra recebe um aviso por e-mail (CT14).

    - Reserva **confirmada**: só até 24 horas antes do início (CT05); 100% do valor pago é
      estornado pelo provedor de pagamento (``valor_estorno`` e ``estornos``, tarefa 54). Com
      menos de 24 horas: ``422 PRAZO_CANCELAMENTO_EXCEDIDO`` (CT06).
    - Reserva **aguardando pagamento**: pode ser cancelada a qualquer momento, sem estorno.

    Erros: ``404 RESERVA_NAO_ENCONTRADA``,
    ``409 RESERVA_CANCELADA``, ``409 RESERVA_EXPIRADA``, ``409 RESERVA_CONCLUIDA``,
    ``422 PRAZO_CANCELAMENTO_EXCEDIDO`` e ``422 VALIDACAO``.
    """
    reserva = reserva_service.cancelar_reserva(db, codigo, dados or CancelamentoCriar())
    tarefas.add_task(notificacao.enviar_email, notificacao.aviso_de_cancelamento_ao_dono(reserva))
    return CancelamentoRealizado(
        cancelamento=_cancelamento_publico(reserva),
        reserva=ReservaPublica.model_validate(reserva),
    )


@router.get(
    "/{codigo}",
    response_model=ReservaDetalhada,
    summary="Consultar a reserva pelo código (cliente, sem login)",
)
def consultar_reserva(codigo: str, db: DbSession) -> ReservaDetalhada:
    """O cliente consulta a reserva pelo ``codigo`` recebido por e-mail (tarefas 18 e 49), sem
    login e sem diferenciar maiúsculas. Traz os dados da reserva, os pagamentos, o cancelamento
    (com os estornos) e se ainda dá para cancelar (``cancelamento_permitido`` e
    ``cancelamento_ate``). Reserva com o prazo de pagamento vencido já aparece ``expirada``.

    Erros: ``404 RESERVA_NAO_ENCONTRADA``.
    """
    reserva = reserva_service.consultar_reserva(db, codigo)
    return ReservaDetalhada(
        **ReservaPublica.model_validate(reserva).model_dump(),
        pagamentos=[
            PagamentoPublico.model_validate(p)
            for p in sorted(reserva.pagamentos, key=lambda p: (p.criado_em, p.id))
        ],
        cancelamento=_cancelamento_publico(reserva),
        cancelamento_permitido=reserva_service.cancelamento_permitido(reserva),
        cancelamento_ate=reserva_service.limite_para_cancelar(reserva),
    )
