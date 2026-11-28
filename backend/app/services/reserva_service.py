"""Reserva feita pelo cliente sem login (tarefa 14 — HU01, CT01, CT02, CT04).

A reserva nasce ``aguardando_pagamento`` e já ocupa o horário (``reservado``), para que
ninguém mais o reserve enquanto o cliente paga. O prazo para pagar fica em ``expira_em``
(``RESERVA_PRAZO_PAGAMENTO_MINUTOS``); o pagamento e a expiração são as tarefas 15 e 53.
"""

import secrets
from datetime import timedelta

from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.exceptions import AcessoNegadoError, ConflitoError, RegraNegocioError
from app.db.base import utcnow
from app.models import (
    HorarioQuadra,
    PapelUsuario,
    Reserva,
    StatusHorario,
    StatusReserva,
    Usuario,
)
from app.schemas.reserva import ReservaCriar
from app.services import horario_service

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
