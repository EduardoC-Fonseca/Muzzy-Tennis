"""Avaliação da quadra pelo cliente (tarefa 24 — HU06, CT19, CT20, CT21) e consulta das
avaliações com a nota média (tarefa 25).

O cliente não tem login: ele avalia pelo código da reserva, como no cancelamento. Só a reserva
**concluída** (paga, com o horário já encerrado) pode ser avaliada, uma única vez. A nota média
é calculada no banco a cada consulta, então já reflete a avaliação assim que ela é gravada.
"""

from decimal import ROUND_HALF_UP, Decimal

from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload

from app.core.exceptions import AcessoNegadoError, ConflitoError, RegraNegocioError
from app.models import Avaliacao, Quadra, Reserva, StatusReserva, Usuario
from app.models.avaliacao import NOTA_MAX, NOTA_MIN
from app.schemas.avaliacao import AvaliacaoCriar
from app.services import quadra_service, reserva_service

MENSAGEM_SO_QUEM_USOU = (
    "Só quem utilizou a quadra pode avaliar: a avaliação fica disponível depois que o horário "
    "da reserva paga termina."
)


def avaliacao_permitida(reserva: Reserva) -> bool:
    """Mesma regra de ``criar_avaliacao``: reserva concluída, ainda sem avaliação, de cliente
    ativo. Espera a situação já atualizada (``reserva_service.atualizar_situacao``)."""
    return (
        reserva.status == StatusReserva.CONCLUIDA
        and reserva.avaliacao is None
        and reserva.cliente.ativo
    )


def criar_avaliacao(db: Session, codigo: str, dados: AvaliacaoCriar) -> Avaliacao:
    """Grava a avaliação da reserva (CT19), vinculada à reserva, à quadra e ao cliente.

    - Cliente desativado: ``403 CLIENTE_INATIVO``.
    - Reserva não concluída (aguardando pagamento, confirmada com o horário ainda por vir,
      cancelada ou expirada): ``422 AVALIACAO_NAO_PERMITIDA`` (CT20). A reserva confirmada
      cujo horário já terminou é concluída aqui mesmo, sem esperar a rotina periódica.
    - Já avaliada: ``409 AVALIACAO_JA_REALIZADA`` (uma avaliação por reserva).
    """
    reserva = reserva_service.obter_reserva_por_codigo(db, codigo, travar=True)
    if not reserva.cliente.ativo:
        raise AcessoNegadoError(
            "Este e-mail está desativado e não pode avaliar quadras.", code="CLIENTE_INATIVO"
        )

    reserva_service.atualizar_situacao(reserva)
    db.commit()
    if reserva.status != StatusReserva.CONCLUIDA:
        raise RegraNegocioError(
            MENSAGEM_SO_QUEM_USOU,
            code="AVALIACAO_NAO_PERMITIDA",
            extra={"status_reserva": reserva.status.value},
        )
    if reserva.avaliacao is not None:
        raise ConflitoError("Esta reserva já foi avaliada.", code="AVALIACAO_JA_REALIZADA")

    avaliacao = Avaliacao(
        reserva=reserva,
        quadra_id=reserva.quadra_id,
        cliente_id=reserva.cliente_id,
        nota=dados.nota,
        comentario=dados.comentario,
    )
    db.add(avaliacao)
    try:
        db.commit()
    except IntegrityError:  # duas avaliações simultâneas da mesma reserva
        db.rollback()
        raise ConflitoError(
            "Esta reserva já foi avaliada.", code="AVALIACAO_JA_REALIZADA"
        ) from None
    db.refresh(avaliacao)  # criado_em como o banco gravou, igual ao que a listagem mostra
    return avaliacao


def resumo_da_quadra(db: Session, quadra_id: int) -> dict:
    """Nota média (uma casa decimal), total e quantas avaliações de cada nota (tarefa 25)."""
    contagem = dict(
        db.execute(
            select(Avaliacao.nota, func.count())
            .where(Avaliacao.quadra_id == quadra_id)
            .group_by(Avaliacao.nota)
        ).all()
    )
    total = sum(contagem.values())
    soma = sum(nota * qtd for nota, qtd in contagem.items())
    media = (
        float((Decimal(soma) / total).quantize(Decimal("0.1"), rounding=ROUND_HALF_UP))
        if total
        else None
    )
    return {
        "nota_media": media,
        "total_avaliacoes": total,
        "distribuicao": {str(n): contagem.get(n, 0) for n in range(NOTA_MIN, NOTA_MAX + 1)},
    }


def listar_avaliacoes(
    db: Session, quadra_id: int, usuario: Usuario | None, *, pagina: int, por_pagina: int
) -> tuple[Quadra, list[Avaliacao], dict]:
    """Avaliações da quadra, das mais recentes, com o resumo. Segue a visibilidade da quadra:
    inativa (ou de dono inativo) só para o dono e o administrador; para os demais, 404."""
    quadra = quadra_service.obter_quadra_visivel(db, quadra_id, usuario)
    avaliacoes = db.scalars(
        select(Avaliacao)
        .where(Avaliacao.quadra_id == quadra.id)
        .options(
            selectinload(Avaliacao.cliente),
            selectinload(Avaliacao.reserva).selectinload(Reserva.horario),
        )
        .order_by(Avaliacao.criado_em.desc(), Avaliacao.id.desc())
        .limit(por_pagina)
        .offset((pagina - 1) * por_pagina)
    ).all()
    return quadra, list(avaliacoes), resumo_da_quadra(db, quadra.id)
