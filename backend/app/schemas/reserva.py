"""Contratos da reserva feita pelo cliente sem login (tarefa 14 — HU01, CT01, CT02, CT04)."""

from datetime import date

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.models.enums import MetodoPagamento, StatusEstorno, StatusPagamento, StatusReserva
from app.schemas.avaliacao import AvaliacaoPublica
from app.schemas.common import DataHora, Dinheiro
from app.schemas.horario import Hora
from app.schemas.usuario import Email, Nome, Telefone
from app.services.provedor_pagamento import ResultadoSimulado


class ReservaCriar(BaseModel):
    """Corpo de POST /reservas. O cliente não tem conta: ele se identifica pelo e-mail (D1)."""

    model_config = ConfigDict(extra="forbid")

    quadra_id: int = Field(gt=0)
    horario_id: int = Field(gt=0)
    quantidade_jogadores: int = Field(ge=1, description="Até o limite_jogadores da quadra")
    nome: Nome
    email: Email
    telefone: Telefone = None
    observacoes: str | None = Field(default=None, max_length=300)

    @field_validator("observacoes")
    @classmethod
    def _observacoes(cls, v: str | None) -> str | None:
        v = (v or "").strip()
        return v or None


class ClienteDaReserva(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    nome: str
    email: str
    telefone: str | None


class QuadraDaReserva(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    nome: str
    endereco: str
    numero: str | None
    bairro: str
    cidade: str
    estado: str


class HorarioDaReserva(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    data: date
    hora_inicio: Hora
    hora_fim: Hora


class ReservaPublica(BaseModel):
    """A reserva como o cliente a vê. O ``codigo`` identifica a reserva nas próximas etapas
    (pagamento, consulta e cancelamento)."""

    model_config = ConfigDict(from_attributes=True)

    codigo: str
    status: StatusReserva
    quantidade_jogadores: int
    valor_total: Dinheiro
    observacoes: str | None
    expira_em: DataHora | None  # prazo para pagar; depois disso a reserva expira (CT03)
    confirmada_em: DataHora | None  # quando o pagamento foi aprovado (CT01)
    criado_em: DataHora
    quadra: QuadraDaReserva
    horario: HorarioDaReserva
    cliente: ClienteDaReserva


class PagamentoCriar(BaseModel):
    """Corpo de POST /reservas/{codigo}/pagamento. O pagamento é simulado: nenhum dado de
    cartão é enviado."""

    model_config = ConfigDict(extra="forbid")

    metodo: MetodoPagamento
    resultado_simulado: ResultadoSimulado = Field(
        default="aprovado",
        description="Só no pagamento simulado: 'recusado' demonstra um pagamento não aprovado "
        "(CT13).",
    )


class CancelamentoCriar(BaseModel):
    """Corpo (opcional) de POST /reservas/{codigo}/cancelamento: o código basta para cancelar."""

    model_config = ConfigDict(extra="forbid")

    motivo: str | None = Field(default=None, max_length=300)

    @field_validator("motivo")
    @classmethod
    def _motivo(cls, v: str | None) -> str | None:
        v = (v or "").strip()
        return v or None


class EstornoPublico(BaseModel):
    """Devolução de um pagamento (tarefa 54)."""

    model_config = ConfigDict(from_attributes=True)

    valor: Dinheiro
    status: StatusEstorno
    codigo_transacao: str | None
    solicitado_em: DataHora
    processado_em: DataHora | None


class CancelamentoPublico(BaseModel):
    motivo: str | None
    dentro_regra_24h: bool = Field(
        description="Se o cancelamento foi feito com a antecedência mínima (24 horas)"
    )
    percentual_estorno: Dinheiro = Field(description="Percentual do valor pago a devolver")
    valor_estorno: Dinheiro = Field(description="Valor a devolver ao cliente (0 se nada foi pago)")
    cancelado_em: DataHora
    estornos: list[EstornoPublico] = Field(
        description="Um por pagamento aprovado; vazio se nada foi pago"
    )


class CancelamentoRealizado(BaseModel):
    cancelamento: CancelamentoPublico
    reserva: ReservaPublica


class PagamentoPublico(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    codigo_transacao: str | None
    metodo: MetodoPagamento
    valor: Dinheiro
    status: StatusPagamento
    pago_em: DataHora | None
    criado_em: DataHora


class PagamentoRealizado(BaseModel):
    pagamento: PagamentoPublico
    reserva: ReservaPublica


class ReservaDetalhada(ReservaPublica):
    """Resposta de GET /reservas/{codigo} (tarefas 18 e 49): a reserva com os pagamentos, o
    cancelamento, se ela ainda pode ser cancelada e a avaliação (tarefa 24)."""

    pagamentos: list[PagamentoPublico] = Field(
        description="Tentativas de pagamento, da mais antiga"
    )
    cancelamento: CancelamentoPublico | None = Field(
        description="Preenchido se a reserva foi cancelada ou expirou"
    )
    cancelamento_permitido: bool = Field(
        description="Se o cliente ainda pode cancelar (mesma regra de POST .../cancelamento)"
    )
    cancelamento_ate: DataHora | None = Field(
        description="Reserva confirmada: limite para cancelar com estorno (24 horas antes)"
    )
    avaliacao: AvaliacaoPublica | None = Field(
        description="A avaliação feita pelo cliente, se houver (tarefa 24)"
    )
    avaliacao_permitida: bool = Field(
        description="Se o cliente já pode avaliar: reserva concluída e ainda sem avaliação"
    )
