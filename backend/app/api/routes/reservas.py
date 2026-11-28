"""Reservas do cliente, sem login (tarefa 14). Pagamento, consulta e cancelamento: 15–18."""

from fastapi import APIRouter, status

from app.api.deps import DbSession
from app.schemas.reserva import ReservaCriar, ReservaPublica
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
