"""Contratos da reserva feita pelo cliente sem login (tarefa 14 — HU01, CT01, CT02, CT04)."""

from datetime import date

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.models.enums import StatusReserva
from app.schemas.common import DataHoraUTC, Dinheiro
from app.schemas.horario import Hora
from app.schemas.usuario import Email, Nome, Telefone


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
    expira_em: DataHoraUTC | None  # prazo para pagar; depois disso a reserva expira (CT03)
    criado_em: DataHoraUTC
    quadra: QuadraDaReserva
    horario: HorarioDaReserva
    cliente: ClienteDaReserva
