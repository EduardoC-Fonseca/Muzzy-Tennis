"""Reservas do cliente, sem login: criação (tarefa 14) e pagamento (tarefa 15).
Consulta e cancelamento: tarefas 16 e 18."""

from fastapi import APIRouter, status

from app.api.deps import DbSession
from app.schemas.reserva import (
    PagamentoCriar,
    PagamentoPublico,
    PagamentoRealizado,
    ReservaCriar,
    ReservaPublica,
)
from app.services import reserva_service

router = APIRouter(prefix="/reservas", tags=["Reservas"])


@router.post(
    "",
    response_model=ReservaPublica,
    status_code=status.HTTP_201_CREATED,
    summary="Reservar um horário (cliente, sem login)",
)
def criar_reserva(dados: ReservaCriar, db: DbSession) -> ReservaPublica:
    """O cliente escolhe um horário disponível (``GET /quadras/{id}/horarios``) e se identifica
    pelo nome e e-mail. A reserva nasce ``aguardando_pagamento``, ocupa o horário e precisa ser
    paga até ``expira_em``.

    Erros: ``404 HORARIO_NAO_ENCONTRADO``, ``409 HORARIO_INDISPONIVEL`` (CT02),
    ``409 HORARIO_PASSADO``, ``422 LIMITE_JOGADORES_EXCEDIDO`` (CT04),
    ``422 LIMITE_RESERVAS_DIA``, ``403 CLIENTE_INATIVO`` e ``422 VALIDACAO``.
    """
    return ReservaPublica.model_validate(reserva_service.criar_reserva(db, dados))


@router.post(
    "/{codigo}/pagamento",
    response_model=PagamentoRealizado,
    status_code=status.HTTP_201_CREATED,
    summary="Pagar a reserva (pagamento simulado, sem login)",
    responses={402: {"description": "Pagamento recusado (CT13): a reserva não é confirmada"}},
)
def pagar_reserva(codigo: str, dados: PagamentoCriar, db: DbSession) -> PagamentoRealizado:
    """Paga o ``valor_total`` da reserva pelo ``codigo`` recebido na criação. Aprovado, a reserva
    vira ``confirmada`` (CT01).

    Erros: ``402 PAGAMENTO_RECUSADO`` (CT13; dá para tentar de novo até ``expira_em``),
    ``404 RESERVA_NAO_ENCONTRADA``, ``409 RESERVA_EXPIRADA`` (prazo vencido: o horário é
    liberado), ``409 RESERVA_JA_CONFIRMADA``, ``409 RESERVA_CANCELADA``,
    ``409 RESERVA_CONCLUIDA`` e ``422 VALIDACAO``.
    """
    pagamento, reserva = reserva_service.pagar_reserva(db, codigo, dados)
    return PagamentoRealizado(
        pagamento=PagamentoPublico.model_validate(pagamento),
        reserva=ReservaPublica.model_validate(reserva),
    )
