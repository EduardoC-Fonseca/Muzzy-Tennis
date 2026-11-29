"""Estorno do valor pago quando o cliente cancela dentro do prazo (tarefa 54 — HU02, CT05).

O cancelamento (tarefa 16) define o ``percentual_estorno``. Aqui, cada pagamento aprovado da
reserva ganha um estorno desse percentual, que é enviado ao provedor de pagamento:

- aprovado: estorno ``processado`` e pagamento ``estornado`` (ou ``estornado_parcialmente``);
- recusado pelo provedor: estorno ``recusado``, pagamento continua ``pago`` (exige ação manual);
- erro de comunicação: estorno continua ``pendente`` e a rotina periódica tenta de novo
  (``processar_estornos_pendentes``).
"""

import logging
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.base import utcnow
from app.models import Cancelamento, Estorno, Pagamento, StatusEstorno, StatusPagamento
from app.services.provedor_pagamento import obter_provedor

logger = logging.getLogger(__name__)

_CENTAVOS = Decimal("0.01")


def solicitar_estornos(cancelamento: Cancelamento, pagamentos: list[Pagamento]) -> list[Estorno]:
    """Cria os estornos ``pendentes`` dos pagamentos aprovados. Não faz commit."""
    estornos = []
    for pagamento in pagamentos:
        if pagamento.status != StatusPagamento.PAGO:
            continue
        valor = (pagamento.valor * cancelamento.percentual_estorno / 100).quantize(_CENTAVOS)
        if valor <= 0:
            continue
        estornos.append(
            Estorno(
                pagamento=pagamento,
                cancelamento=cancelamento,
                valor=valor,
                status=StatusEstorno.PENDENTE,
            )
        )
    return estornos


def _travar_pendente(db: Session, estorno_id: int) -> Estorno | None:
    """Trava o estorno se ele ainda estiver pendente. ``SKIP LOCKED`` impede que o
    cancelamento e a rotina periódica enviem o mesmo estorno duas vezes ao provedor."""
    return db.scalar(
        select(Estorno)
        .where(Estorno.id == estorno_id, Estorno.status == StatusEstorno.PENDENTE)
        .with_for_update(skip_locked=True)
    )


def processar_estorno(db: Session, estorno_id: int) -> bool:
    """Envia um estorno pendente ao provedor e grava o resultado. Devolve se houve resposta do
    provedor; em caso de erro, o estorno continua pendente."""
    estorno = _travar_pendente(db, estorno_id)
    if estorno is None:
        db.rollback()
        return False
    pagamento = estorno.pagamento
    try:
        resultado = obter_provedor().estornar(
            transacao_original=pagamento.codigo_transacao or "", valor=estorno.valor
        )
    except Exception:
        db.rollback()
        logger.exception("Falha ao enviar o estorno %d ao provedor; fica pendente", estorno_id)
        return False

    estorno.codigo_transacao = resultado.codigo_transacao
    if resultado.aprovado:
        estorno.status = StatusEstorno.PROCESSADO
        estorno.processado_em = utcnow()
        pagamento.status = (
            StatusPagamento.ESTORNADO
            if estorno.valor >= pagamento.valor
            else StatusPagamento.ESTORNADO_PARCIALMENTE
        )
    else:
        estorno.status = StatusEstorno.RECUSADO
        logger.warning(
            "Estorno %d recusado pelo provedor: %s", estorno_id, resultado.motivo or "sem motivo"
        )
    db.commit()
    return True


def processar_estornos_pendentes(db: Session, *, limite: int = 100) -> int:
    """Tenta de novo os estornos que ficaram pendentes. Devolve quantos foram respondidos."""
    ids = db.scalars(
        select(Estorno.id)
        .where(Estorno.status == StatusEstorno.PENDENTE)
        .order_by(Estorno.solicitado_em)
        .limit(limite)
    ).all()
    db.rollback()  # encerra a leitura; cada estorno é travado e gravado separadamente
    return sum(processar_estorno(db, estorno_id) for estorno_id in ids)
