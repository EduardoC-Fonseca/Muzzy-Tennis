"""Rotina periódica da API: expira as reservas cujo prazo de pagamento terminou (tarefa 53, CT03),
conclui as reservas confirmadas cujo horário já terminou, pedindo ao cliente que avalie a quadra
(tarefa 24), e tenta de novo os estornos que ficaram pendentes por falha do provedor
(tarefa 54).

Roda dentro do processo da API, iniciada no ``lifespan`` do FastAPI, a cada
``EXPIRACAO_INTERVALO_SEGUNDOS`` (0 desliga). Com vários workers, cada um roda a sua; as
travas ``SKIP LOCKED`` evitam que dois processem a mesma reserva. Para rodar uma vez, fora da
API (ex.: cron): ``python -m app.scripts.expirar_reservas``.
"""

import asyncio
import contextlib
import logging
from collections.abc import AsyncIterator

from app.core.config import settings
from app.db.session import SessionLocal
from app.services import notificacao
from app.services.estorno_service import processar_estornos_pendentes
from app.services.reserva_service import (
    concluir_reservas_encerradas,
    deve_pedir_avaliacao,
    expirar_reservas_vencidas,
)

logger = logging.getLogger(__name__)


def executar_expiracao() -> int:
    """Uma execução da rotina, com sessão própria. Devolve quantas reservas expiraram."""
    with SessionLocal() as db:
        total = expirar_reservas_vencidas(db)
        concluidas = concluir_reservas_encerradas(db)
        # Monta os e-mails enquanto a sessão está aberta; o envio fica para depois dela.
        pedidos = [
            notificacao.pedido_de_avaliacao_ao_cliente(r)
            for r in concluidas
            if deve_pedir_avaliacao(r)
        ]
        estornos = processar_estornos_pendentes(db)
    if total:
        logger.info("Reservas expiradas por falta de pagamento: %d", total)
    if concluidas:
        logger.info("Reservas concluídas (horário encerrado): %d", len(concluidas))
    for mensagem in pedidos:  # uma falha no envio só vai para o log (enviar_email)
        notificacao.enviar_email(mensagem)
    if estornos:
        logger.info("Estornos pendentes reenviados ao provedor: %d", estornos)
    return total


async def _laco_de_expiracao(intervalo: int) -> None:
    while True:
        try:
            # A sessão do banco é síncrona: roda numa thread para não travar as requisições.
            await asyncio.to_thread(executar_expiracao)
        except Exception:  # um erro (ex.: banco fora do ar) não pode parar a rotina
            logger.exception("Falha ao expirar reservas vencidas; nova tentativa no próximo ciclo")
        await asyncio.sleep(intervalo)


@contextlib.asynccontextmanager
async def rotinas_periodicas() -> AsyncIterator[None]:
    intervalo = settings.expiracao_intervalo_segundos
    if intervalo <= 0:
        yield
        return
    tarefa = asyncio.create_task(_laco_de_expiracao(intervalo), name="expirar-reservas")
    try:
        yield
    finally:
        tarefa.cancel()
        with contextlib.suppress(asyncio.CancelledError):
            await tarefa
