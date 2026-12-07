"""Provedor de pagamento, isolado do resto da aplicação.

Nesta entrega o pagamento é **simulado** (decisão registrada em ``docs/pendencias.md``): nenhum
dado de cartão é coletado e nenhum serviço externo é chamado. Para usar um provedor real, basta
implementar ``ProvedorPagamento`` e devolvê-lo em ``obter_provedor`` conforme
``PAGAMENTO_PROVEDOR``; o serviço de reservas não muda.
"""

import uuid
from dataclasses import dataclass
from decimal import Decimal
from typing import Literal, Protocol

from app.core.config import settings
from app.models import MetodoPagamento

ResultadoSimulado = Literal["aprovado", "recusado"]


@dataclass(frozen=True)
class ResultadoPagamento:
    aprovado: bool
    codigo_transacao: str
    motivo: str | None = None  # por que foi recusado


class ProvedorPagamento(Protocol):
    def cobrar(
        self,
        *,
        referencia: str,
        valor: Decimal,
        metodo: MetodoPagamento,
        resultado_simulado: ResultadoSimulado = "aprovado",
    ) -> ResultadoPagamento: ...

    def estornar(self, *, transacao_original: str, valor: Decimal) -> ResultadoPagamento:
        """Devolve ``valor`` da cobrança ``transacao_original`` (tarefa 54)."""
        ...


class ProvedorSimulado:
    """Aprova o pagamento, a menos que ``resultado_simulado`` peça a recusa. Serve para
    demonstrar o CT13 (pagamento não aprovado) sem um provedor real."""

    def cobrar(
        self,
        *,
        referencia: str,
        valor: Decimal,
        metodo: MetodoPagamento,
        resultado_simulado: ResultadoSimulado = "aprovado",
    ) -> ResultadoPagamento:
        codigo = f"SIM-{uuid.uuid4().hex[:20].upper()}"
        if resultado_simulado == "recusado":
            return ResultadoPagamento(
                aprovado=False,
                codigo_transacao=codigo,
                motivo="Pagamento recusado pela operadora (simulação).",
            )
        return ResultadoPagamento(aprovado=True, codigo_transacao=codigo)

    def estornar(self, *, transacao_original: str, valor: Decimal) -> ResultadoPagamento:
        """Sempre aprova: na simulação, o valor volta ao cliente na hora."""
        return ResultadoPagamento(
            aprovado=True, codigo_transacao=f"SIM-{uuid.uuid4().hex[:20].upper()}"
        )


def obter_provedor() -> ProvedorPagamento:
    if settings.pagamento_provedor == "simulado":
        return ProvedorSimulado()
    raise RuntimeError(f"Provedor de pagamento desconhecido: {settings.pagamento_provedor}")
