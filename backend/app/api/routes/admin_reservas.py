"""Consulta administrativa das reservas de todas as quadras."""

from datetime import date
from typing import Annotated

from fastapi import APIRouter, Depends, Query

from app.api.deps import DbSession, exigir_papel
from app.models import PapelUsuario, StatusReserva
from app.schemas.common import Pagina
from app.schemas.reserva import ReservaPublica
from app.services import reserva_service


router = APIRouter(
    prefix="/admin",
    tags=["Administração - Reservas"],
    dependencies=[Depends(exigir_papel(PapelUsuario.ADMINISTRADOR))],
)


@router.get(
    "/reservas",
    response_model=Pagina[ReservaPublica],
    summary="Listar todas as reservas (administrador)",
)
def listar_reservas_admin(
    db: DbSession,
    nome: Annotated[str | None, Query(max_length=150)] = None,
    status: Annotated[list[StatusReserva] | None, Query()] = None,
    data_inicio: date | None = None,
    data_fim: date | None = None,
    pagina: Annotated[int, Query(ge=1)] = 1,
    por_pagina: Annotated[int, Query(ge=1, le=100)] = 20,
) -> Pagina[ReservaPublica]:
    """Lista reservas de todas as quadras, com filtros e paginação."""

    reservas, total = reserva_service.listar_reservas_admin(
        db,
        nome_quadra=nome,
        status=status,
        data_inicio=data_inicio,
        data_fim=data_fim,
        pagina=pagina,
        por_pagina=por_pagina,
    )

    itens = [ReservaPublica.model_validate(r) for r in reservas]

    return Pagina[ReservaPublica].montar(
        itens, total, pagina, por_pagina
    )
