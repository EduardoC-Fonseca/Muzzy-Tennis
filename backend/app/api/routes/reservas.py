"""Reservas do cliente, sem login: criação (tarefa 14), pagamento (tarefa 15) e cancelamento
(tarefa 16), com e-mails ao cliente (tarefa 69). Consulta: tarefas 18 e 49."""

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
    ReservaPublica,
)
from app.services import notificacao, reserva_service

router = APIRouter(prefix="/reservas", tags=["Reservas"])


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
    codigo: str, dados: CancelamentoCriar, db: DbSession, tarefas: BackgroundTasks
) -> CancelamentoRealizado:
    """O cliente cancela pelo ``codigo`` da reserva, confirmando o ``email`` usado nela (HU02).
    O horário volta para a disponibilidade e o dono da quadra recebe um aviso por e-mail (CT14).

    - Reserva **confirmada**: só até 24 horas antes do início (CT05); 100% do valor pago é
      estornado pelo provedor de pagamento (``valor_estorno`` e ``estornos``, tarefa 54). Com
      menos de 24 horas: ``422 PRAZO_CANCELAMENTO_EXCEDIDO`` (CT06).
    - Reserva **aguardando pagamento**: pode ser cancelada a qualquer momento, sem estorno.

    Erros: ``404 RESERVA_NAO_ENCONTRADA`` (código inexistente ou e-mail diferente),
    ``409 RESERVA_CANCELADA``, ``409 RESERVA_EXPIRADA``, ``409 RESERVA_CONCLUIDA``,
    ``422 PRAZO_CANCELAMENTO_EXCEDIDO`` e ``422 VALIDACAO``.
    """
    reserva = reserva_service.cancelar_reserva(db, codigo, dados)
    tarefas.add_task(notificacao.enviar_email, notificacao.aviso_de_cancelamento_ao_dono(reserva))
    cancelamento = reserva.cancelamento
    return CancelamentoRealizado(
        cancelamento=CancelamentoPublico(
            motivo=cancelamento.motivo,
            dentro_regra_24h=cancelamento.dentro_regra_24h,
            percentual_estorno=cancelamento.percentual_estorno,
            valor_estorno=reserva_service.valor_do_estorno(reserva),
            cancelado_em=cancelamento.cancelado_em,
            estornos=[EstornoPublico.model_validate(e) for e in cancelamento.estornos],
        ),
        reserva=ReservaPublica.model_validate(reserva),
    )
